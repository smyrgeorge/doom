;;; $DOOMDIR/config/commit/git.el -*- lexical-binding: t; -*-
;; The repository's changes, as the commit panel shows them (config/commit.el,
;; THE CHANGES). Loaded from config/commit.el, once Magit is.

(require 'cl-lib)
(require 'magit)

(cl-defstruct (+my/commit-repo (:constructor +my/commit--repo) (:copier nil))
  "A repository's changes, read at once by `+my/commit-read'."
  root                                  ; its top folder, with a slash
  branch                                ; nil when detached
  commit                                ; HEAD's hash, nil before the first commit
  upstream ahead behind                 ; nil without an upstream
  files)                                ; `+my/commit-file's, by group then path

(cl-defstruct (+my/commit-file (:constructor +my/commit--file) (:copier nil))
  "A changed file in one group: a file staged in part is two of these."
  path                                  ; relative to the root, as git says
  old-path                              ; renamed or copied from
  group                                 ; conflicted, staged, unstaged, untracked
  state                                 ; modified, added, deleted, renamed, copied,
                                        ; type-changed, untracked, conflicted
  conflict                              ; conflicted: git's two letters (UU...)
  added removed                         ; its lines, nil when not counted
  binary                                ; non-nil: no lines to count
  submodule)                            ; non-nil: a submodule (or a repository in it)

(defconst +my/commit-groups '(conflicted staged unstaged untracked)
  "The groups, in the order the panel shows them.")

(defconst +my/commit--states
  '((?M . modified) (?T . type-changed) (?A . added) (?D . deleted)
    (?R . renamed) (?C . copied) (?U . conflicted))
  "git status's letters, and the states they say.")

;; ====== GIT ======

(defun +my/commit--git (&rest args)
  "git ARGS' output, split at its NULs, through Magit (its settings, its log
of failures). --no-optional-locks: reading never writes the index, which the
gutter's watcher would take for a change (config/git/gutter.el)."
  (apply #'magit-git-items "--no-optional-locks" args))

;; ====== PARSING ======

(defun +my/commit--parse-numstat (items)
  "ITEMS (git diff --numstat -z's, split at its NULs): a hash table, a path
-> (ADDED . REMOVED), or `binary'. A rename's counts under its new path."
  (let ((counts (make-hash-table :test #'equal)))
    (while items
      (let ((item (pop items)))
        (when (string-match "\\`\\([0-9]+\\|-\\)\t\\([0-9]+\\|-\\)\t\\(.*\\)\\'" item)
          (let ((added (match-string 1 item))
                (removed (match-string 2 item))
                (path (match-string 3 item)))
            (when (string-empty-p path)     ; renamed: the old path, then the new
              (pop items)
              (setq path (pop items)))
            (when path
              (puthash path (if (equal added "-")
                                'binary
                              (cons (string-to-number added) (string-to-number removed)))
                       counts))))))
    counts))

(defun +my/commit--state (letter)
  "The state git status's LETTER says."
  (alist-get letter +my/commit--states 'modified))

(defun +my/commit--parse-status (items)
  "ITEMS (git status --porcelain=v2 --branch -z's, split at its NULs):
\(HEADERS . FILES), HEADERS an alist of the branch's (oid, head, upstream,
ab), FILES `+my/commit-file's without counts, in git's order."
  (let (headers files)
    (while items
      (let ((item (pop items)))
        (cond
         ((string-match "\\`# branch\\.\\([a-z]+\\) \\(.*\\)\\'" item)
          (push (cons (match-string 1 item) (match-string 2 item)) headers))
         ;; 1 XY sub mH mI mW hH hI path / 2 ... Xscore path, then its old path.
         ((string-match (concat "\\`\\([12]\\) \\(.\\)\\(.\\) \\(\\S-+\\)"
                                "\\(?: \\S-+\\)\\{5\\}\\(?: \\(\\S-+\\)\\)?"
                                " \\(.*\\)\\'")
                        item)
          (let* ((renamed (equal (match-string 1 item) "2"))
                 (x (aref (match-string 2 item) 0))
                 (y (aref (match-string 3 item) 0))
                 (submodule (string-prefix-p "S" (match-string 4 item)))
                 ;; An ordinary entry has no score field: its path took it.
                 (path (if renamed
                           (match-string 6 item)
                         (concat (and (match-string 5 item) (concat (match-string 5 item) " "))
                                 (match-string 6 item))))
                 (old (and renamed (pop items))))
            (dolist (side (list (cons 'staged x) (cons 'unstaged y)))
              (unless (eq (cdr side) ?.)
                (push (+my/commit--file
                       :path path :group (car side) :state (+my/commit--state (cdr side))
                       :old-path (and (memq (cdr side) '(?R ?C)) old)
                       :submodule submodule)
                      files)))))
         ;; u XY sub m1 m2 m3 mW h1 h2 h3 path
         ((string-match "\\`u \\(..\\) \\S-+\\(?: \\S-+\\)\\{7\\} \\(.*\\)\\'" item)
          (push (+my/commit--file :path (match-string 2 item) :group 'conflicted
                                  :state 'conflicted :conflict (match-string 1 item))
                files))
         ((string-match "\\`\\? \\(.*\\)\\'" item)
          (let ((path (match-string 1 item)))
            (push (+my/commit--file :path path :group 'untracked :state 'untracked
                                    ;; A repository inside, not one of its files.
                                    :submodule (string-suffix-p "/" path))
                  files))))))
    (cons headers (nreverse files))))

;; ====== COUNTS ======

(defun +my/commit--count-lines (file)
  "FILE's lines, as git would count them for a new file; `binary' (a NUL in
its first 8000 bytes, as git looks); nil when too large to count
\(`+my/commit-count-max-size') or unreadable. A link: one line, its target."
  (cond
   ((file-symlink-p file) 1)
   ((let ((size (file-attribute-size (file-attributes file))))
      (and size (<= size +my/commit-count-max-size) (file-regular-p file)))
    (with-temp-buffer
      (set-buffer-multibyte nil)
      (condition-case nil
          (progn
            (insert-file-contents-literally file)
            (goto-char (point-min))
            (if (search-forward "\0" (min (point-max) 8001) t)
                'binary
              (count-lines (point-min) (point-max))))
        (file-error nil))))))

(defun +my/commit--count (file counts)
  "FILE (a `+my/commit-file') with its lines from COUNTS (see
`+my/commit--parse-numstat'), or counted for an untracked one."
  (let ((count (if (eq (+my/commit-file-group file) 'untracked)
                   (and (not (+my/commit-file-submodule file))
                        (when-let* ((lines (+my/commit--count-lines (+my/commit-file-path file))))
                          (if (eq lines 'binary) 'binary (cons lines 0))))
                 (and counts (gethash (+my/commit-file-path file) counts)))))
    (cond ((eq count 'binary) (setf (+my/commit-file-binary file) t))
          (count (setf (+my/commit-file-added file) (car count)
                       (+my/commit-file-removed file) (cdr count))))
    file))

;; ====== READING ======

(defun +my/commit-read (&optional directory)
  "The changes of the repository DIRECTORY (`default-directory' by default)
is in, a `+my/commit-repo'; nil outside one. Three git calls (see
config/commit.el, THE CHANGES)."
  (when-let* ((root (magit-toplevel (or directory default-directory))))
    (let* ((default-directory root)
           (status (+my/commit--parse-status
                    (+my/commit--git "status" "--porcelain=v2" "--branch" "-z"
                                     "--untracked-files=all")))
           (files (cdr status))
           (headers (car status))
           (staged (and (seq-some (lambda (f) (eq (+my/commit-file-group f) 'staged)) files)
                        (+my/commit--parse-numstat
                         (+my/commit--git "diff" "--cached" "--numstat" "-z" "-M"))))
           (unstaged (and (seq-some (lambda (f) (eq (+my/commit-file-group f) 'unstaged)) files)
                          (+my/commit--parse-numstat
                           (+my/commit--git "diff" "--numstat" "-z" "-M"))))
           (ab (alist-get "ab" headers nil nil #'equal))
           (head (alist-get "head" headers nil nil #'equal))
           (oid (alist-get "oid" headers nil nil #'equal)))
      (dolist (file files)
        (+my/commit--count file (pcase (+my/commit-file-group file)
                                  ('staged staged)
                                  ('unstaged unstaged))))
      (+my/commit--repo
       :root root
       :branch (and head (not (equal head "(detached)")) head)
       :commit (and oid (not (equal oid "(initial)")) oid)
       :upstream (alist-get "upstream" headers nil nil #'equal)
       :ahead (and ab (string-match "\\`\\+\\([0-9]+\\) -\\([0-9]+\\)\\'" ab)
                   (string-to-number (match-string 1 ab)))
       :behind (and ab (string-match "\\`\\+\\([0-9]+\\) -\\([0-9]+\\)\\'" ab)
                    (string-to-number (match-string 2 ab)))
       :files (cl-loop for group in +my/commit-groups
                       append (cl-remove-if-not (lambda (f) (eq (+my/commit-file-group f) group))
                                                files))))))

;; ====== ASKING ======

(defun +my/commit-group-files (repo group)
  "REPO's files in GROUP (one of `+my/commit-groups'), by path."
  (cl-remove-if-not (lambda (file) (eq (+my/commit-file-group file) group))
                    (+my/commit-repo-files repo)))

(defun +my/commit-totals (files)
  "(ADDED . REMOVED): the lines FILES (`+my/commit-file's) add and remove,
those counted."
  (cons (apply #'+ (delq nil (mapcar #'+my/commit-file-added files)))
        (apply #'+ (delq nil (mapcar #'+my/commit-file-removed files)))))

(defun +my/commit-file-name (repo file)
  "FILE's (a `+my/commit-file' of REPO) absolute name."
  (expand-file-name (+my/commit-file-path file) (+my/commit-repo-root repo)))

(defun +my/commit-staged-p (repo)
  "Non-nil when REPO has staged changes."
  (seq-some (lambda (file) (eq (+my/commit-file-group file) 'staged))
            (+my/commit-repo-files repo)))
