;;; $DOOMDIR/config/agent-shell/skills.el -*- lexical-binding: t; -*-
;; This config's skills (skills/NAME/SKILL.md), and those of other people's
;; skill repositories (.agent-skills/FOLDER/), in a session's / menu, for any
;; agent. Loaded from config/agent-shell.el; in a batch Emacs too, by
;; cmd/skills (with skills-sync.el), so it needs nothing of Doom's.
;;
;; The / menu is the agent's: the commands it sends as a session starts
;; (ACP's available_commands_update), and a message starting with one goes to
;; it as it is. This config's skills join that menu, after the agent's
;; commands, each its name after `+my/agent-shell-skills-prefix' (doom-),
;; with its description (ending "(this config)"). A message starting with
;; one, "/doom-brainstorming offline sync", stays so in the session; the
;; agent gets "Use this Emacs config's skill brainstorming: read SKILL.md's
;; path first and follow it." and then "offline sync". A skill the agent has
;; a command of the same name for (with no prefix, one installed in Claude
;; Code too) is left to the agent's: not in the menu twice, not rewritten.
;;
;; Then each skill repository's, a folder of
;; `+my/agent-shell-skill-repositories-directory' (.agent-skills/), whether
;; the manifest lists it or it was cloned by hand: every SKILL.md under its
;; skills/, at any depth, but in its manifest's :exclude folders, each its
;; name after the folder's name and a -, or its manifest's :prefix
;; (/mattpocock-tdd), its description ending "(FOLDER)". Its skills name
;; each other by name alone ("use the grilling skill"), so the agent is told
;; where the others are too. The manifest is two files merged by name:
;; .agent-skills/skills.eld, committed, then yours, .local/skills.eld
;; (`+my/agent-shell-skill-repositories-local-manifest'), whose entry
;; replaces the committed one of its name, or adds a repository.
;;
;; The skills are read once, not on each / completion: again once a folder
;; is added to or removed from skills/ or .agent-skills/, a manifest is
;; saved, after a sync (skills-sync.el), or with M-x
;; +my/agent-shell-skills-refresh.

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(defun +my/agent-shell--skill-frontmatter (file)
  "The name and description in FILE's frontmatter (a SKILL.md's), as
\(NAME . DESCRIPTION), either nil if missing. A value on its key's line,
quoted or not, or on the indented lines after it (YAML's >- and |), these
joined by spaces."
  (with-temp-buffer
    (insert-file-contents file)
    (goto-char (point-min))
    (when (looking-at-p "---[ \t]*$")
      (let ((end (save-excursion
                   (forward-line 1)
                   (and (re-search-forward "^---[ \t]*$" nil t) (match-beginning 0))))
            name description)
        (forward-line 1)
        (while (and end (< (point) end))
          (if (not (looking-at "\\([[:alnum:]_-]+\\):[ \t]*\\(.*?\\)[ \t]*$"))
              (forward-line 1)
            (let ((key (match-string 1))
                  (value (match-string 2))
                  lines)
              (forward-line 1)
              (if (member value '("" ">" ">-" ">+" "|" "|-" "|+"))
                  (progn
                    (while (and (< (point) end)
                                (looking-at "\\(?:[ \t]+\\(.*\\)\\)?$"))
                      (when-let* ((line (match-string 1)))
                        (push (string-trim line) lines))
                      (forward-line 1))
                    (setq value (string-join (nreverse (delete "" lines)) " ")))
                (when (string-match "\\`\\([\"']\\)\\(.*\\)\\1\\'" value)
                  (setq value (match-string 2 value))))
              (pcase key
                ("name" (setq name value))
                ("description" (setq description value))))))
        (cons (and name (not (string-empty-p name)) name)
              (and description (not (string-empty-p description)) description))))))

(defun +my/agent-shell--read-skill (file &rest properties)
  "The skill of FILE, a SKILL.md: a plist, :name (its frontmatter's, else
its folder's), :description (or nil) and :file, then PROPERTIES."
  (let ((meta (+my/agent-shell--skill-frontmatter file)))
    `(:name ,(or (car meta) (file-name-nondirectory (directory-file-name (file-name-directory file))))
      :description ,(cdr meta)
      :file ,file
      ,@properties)))

(defun +my/agent-shell--sort-skills (skills)
  "SKILLS by name."
  (sort skills (lambda (a b) (string< (plist-get a :name) (plist-get b :name)))))

(defun +my/agent-shell--config-skills ()
  "This config's skills, by name: each folder's of
`+my/agent-shell-skills-directory' with a SKILL.md."
  (let (skills)
    (when (file-directory-p +my/agent-shell-skills-directory)
      (dolist (dir (directory-files +my/agent-shell-skills-directory t "\\`[^.]"))
        (let ((file (expand-file-name "SKILL.md" dir)))
          (when (file-readable-p file)
            (push (+my/agent-shell--read-skill file) skills)))))
    (+my/agent-shell--sort-skills skills)))

;;; The skill repositories

(defun +my/agent-shell--skills-manifest-files ()
  "The skill repositories' manifests, in the order they're read: skills.eld
in `+my/agent-shell-skill-repositories-directory' (.agent-skills/skills.eld,
committed), then `+my/agent-shell-skill-repositories-local-manifest'
\(.local/skills.eld, yours), unless nil."
  (delq nil (list (expand-file-name "skills.eld" +my/agent-shell-skill-repositories-directory)
                  (and +my/agent-shell-skill-repositories-local-manifest
                       (expand-file-name +my/agent-shell-skill-repositories-local-manifest)))))

(defun +my/agent-shell--read-skills-manifest (file)
  "The entries of FILE, a manifest of skill repositories: each (NAME .
PROPERTIES), NAME a string (its folder), PROPERTIES a plist (:url,
:branch, :prefix, :exclude). No FILE, or an empty one: nil. One that can't
be read, or an entry that isn't (NAME :PROPERTY VALUE...): an error."
  (when (file-readable-p file)
    (let ((entries (with-temp-buffer
                     (insert-file-contents file)
                     (set-syntax-table emacs-lisp-mode-syntax-table) ; its ; comments
                     (cl-flet ((skip () (forward-comment (buffer-size))))
                       (condition-case err
                           (unless (progn (skip) (eobp))
                             (prog1 (read (current-buffer))
                               (unless (progn (skip) (eobp))
                                 (error "Text after the list, line %d" (line-number-at-pos)))))
                         (error (error "%s: %s" (abbreviate-file-name file)
                                       (error-message-string err))))))))
      (unless (listp entries)
        (error "%s: not a list of repositories" (abbreviate-file-name file)))
      (mapcar (lambda (entry)
                (pcase entry
                  (`(,(and name (or (pred symbolp) (pred stringp))) . ,(and properties (pred plistp)))
                   (cons (format "%s" name) properties))
                  (_ (error "%s: not (NAME :url URL ...): %S" (abbreviate-file-name file) entry))))
              entries))))

(defun +my/agent-shell--merge-skills-manifests (manifests)
  "The entries of MANIFESTS (lists of them, each as
`+my/agent-shell--read-skills-manifest' reads them) merged by name, in
their order: a later manifest's entry replaces, in its place, the whole
entry of its name an earlier one has; one with a new name comes after."
  (seq-reduce (lambda (merged entries)
                (append (mapcar (lambda (entry) (or (assoc (car entry) entries) entry)) merged)
                        (seq-remove (lambda (entry) (assoc (car entry) merged)) entries)))
              manifests nil))

(defun +my/agent-shell-skills-manifest ()
  "The skill repositories to clone and pull, and their properties: the
entries of .agent-skills/skills.eld, then of your .local/skills.eld (see
`+my/agent-shell--skills-manifest-files'), merged by name: one of yours
replaces the committed one of its name, one with a new name adds a
repository. Each (NAME . PROPERTIES), NAME a string (its folder),
PROPERTIES a plist (:url, :branch, :prefix, :exclude). No manifest, or
empty ones: nil. One that can't be read, or an entry that isn't (NAME
:PROPERTY VALUE...): an error, naming its file."
  (+my/agent-shell--merge-skills-manifests
   (mapcar #'+my/agent-shell--read-skills-manifest (+my/agent-shell--skills-manifest-files))))

(defun +my/agent-shell--skills-manifest-quietly ()
  "`+my/agent-shell-skills-manifest' for the / menu: a manifest that can't
be read left out, its error a message. A broken .local/skills.eld leaves
the committed entries in force."
  (+my/agent-shell--merge-skills-manifests
   (mapcar (lambda (file)
             (condition-case err
                 (+my/agent-shell--read-skills-manifest file)
               (error (message "Skill repositories: %s" (error-message-string err))
                      nil)))
           (+my/agent-shell--skills-manifest-files))))

(defun +my/agent-shell--skill-repository-prefix (folder properties)
  "What the skills of the repository in FOLDER (its name) start with in
the / menu: its manifest PROPERTIES' :prefix (nil: \"\"), else FOLDER and
a -, but for the characters agent-shell completes after a / (letters,
digits, _ and -), - each."
  (if (plist-member properties :prefix)
      (or (plist-get properties :prefix) "")
    (concat (replace-regexp-in-string "[^[:alnum:]_-]" "-" folder) "-")))

(defun +my/agent-shell--skill-excluded-p (dir root excludes)
  "Whether DIR, a folder under ROOT, is one of EXCLUDES (folders relative
to ROOT, as a manifest's :exclude has them: \"misc/\", \"a/b\"; or one
folder, a string)."
  (member (file-name-as-directory (file-relative-name dir root))
          (mapcar (lambda (exclude)
                    (file-name-as-directory
                     (string-trim-left exclude "\\(?:\\./\\|/\\)+")))
                  (seq-filter #'stringp (if (stringp excludes) (list excludes) excludes)))))

(defun +my/agent-shell--repository-skills (dir properties)
  "The skills of the skill repository in DIR, PROPERTIES its manifest's (or
nil), by name: every SKILL.md under its skills/ at any depth, but in hidden
folders and its :exclude ones (relative to skills/). Each also has
:prefix, :repository (DIR's name) and :root (its skills/)."
  (let* ((folder (file-name-nondirectory (directory-file-name dir)))
         (root (file-name-as-directory (expand-file-name "skills" dir)))
         (excludes (plist-get properties :exclude))
         (prefix (+my/agent-shell--skill-repository-prefix folder properties))
         (case-fold-search nil))
    (when (file-directory-p root)
      (+my/agent-shell--sort-skills
       (mapcar (lambda (file)
                 (+my/agent-shell--read-skill file :prefix prefix :repository folder :root root))
               (seq-filter
                #'file-readable-p
                (directory-files-recursively
                 root "\\`SKILL\\.md\\'" nil
                 (lambda (sub)
                   (not (or (string-prefix-p "." (file-name-nondirectory (directory-file-name sub)))
                            (+my/agent-shell--skill-excluded-p sub root excludes)))))))))))

(defun +my/agent-shell--repositories-skills ()
  "Every skill repository's skills: each folder's of
`+my/agent-shell-skill-repositories-directory' (by name), with its
manifest's properties if it lists it."
  (let ((dir +my/agent-shell-skill-repositories-directory))
    (when (file-directory-p dir)
      (let ((manifest (+my/agent-shell--skills-manifest-quietly)))
        (cl-loop for folder in (directory-files dir t "\\`[^.]")
                 when (file-directory-p folder)
                 append (+my/agent-shell--repository-skills
                         folder (cdr (assoc (file-name-nondirectory folder) manifest))))))))

;;; Read once

(defvar +my/agent-shell--skills-cache nil
  "The skills as last read: (STAMP . SKILLS), STAMP
`+my/agent-shell--skills-stamp' then; nil: to read.")

(defun +my/agent-shell--skills-stamp ()
  "The skills folders, each with when it last changed (a folder added or
removed in it), and the manifests, each with when it was last saved (nil:
missing): they're read again once this isn't what it was."
  (mapcar (lambda (file)
            (cons file (file-attribute-modification-time (file-attributes file))))
          (append (list +my/agent-shell-skills-directory +my/agent-shell-skill-repositories-directory)
                  (+my/agent-shell--skills-manifest-files))))

(defun +my/agent-shell-skills ()
  "The skills in the / menu: this config's (by name), then each skill
repository's (by folder, then name). Each a plist: :name, :description
\(or nil) and :file, its SKILL.md; a repository's also :prefix,
:repository (its folder's name) and :root (its skills/). Read once, again
once a folder is added to or removed from skills/ or .agent-skills/, or a
manifest is saved (see `+my/agent-shell--skills-stamp'), or with
`+my/agent-shell-skills-refresh'."
  (let ((stamp (+my/agent-shell--skills-stamp)))
    (unless (equal (car +my/agent-shell--skills-cache) stamp)
      (setq +my/agent-shell--skills-cache
            (cons stamp (append (+my/agent-shell--config-skills)
                                (+my/agent-shell--repositories-skills)))))
    (cdr +my/agent-shell--skills-cache)))

(defun +my/agent-shell-skills-refresh (&optional quiet)
  "Read the skills of the / menu again: this config's and the skill
repositories'. Says how many there are, unless QUIET. They're read again
after a sync too (`+my/agent-shell-skills-sync')."
  (interactive)
  (setq +my/agent-shell--skills-cache nil)
  (let* ((skills (+my/agent-shell-skills))
         (theirs (seq-count (lambda (skill) (plist-get skill :repository)) skills)))
    (unless quiet
      (message "Skills: %d of this config's, %d from other repositories"
               (- (length skills) theirs) theirs))
    skills))

;;; The / menu

(defun +my/agent-shell--skill-command (skill)
  "SKILL's name in the / menu: its name after its repository's prefix, or
this config's skills' `+my/agent-shell-skills-prefix'."
  (concat (if (plist-member skill :prefix)
              (plist-get skill :prefix)
            +my/agent-shell-skills-prefix)
          (plist-get skill :name)))

(defun +my/agent-shell--agent-command-p (name &optional commands)
  "Whether the agent has a command NAME: in COMMANDS, else the current
session's."
  (seq-some (lambda (command) (equal (map-elt command 'name) name))
            (or commands (map-elt agent-shell--state :available-commands))))

(defun +my/agent-shell--skills-commands (commands)
  "COMMANDS (the agent's, as ACP sends them), then the skills it has none
of the same name for, as commands: this config's, then the repositories'."
  (let (seen)
    (append commands
            (cl-loop for skill in (+my/agent-shell-skills)
                     for name = (+my/agent-shell--skill-command skill)
                     unless (or (member name seen)
                                (+my/agent-shell--agent-command-p name commands))
                     do (push name seen)
                     and collect `((name . ,name)
                                   (description
                                    . ,(string-join
                                        (delq nil (list (plist-get skill :description)
                                                        (format "(%s)" (or (plist-get skill :repository)
                                                                           "this config"))))
                                        " ")))))))

(defun +my/agent-shell-skills-completion-a (fn)
  "`agent-shell--command-completion-at-point' (FN): with the input starting
with a /, the agent's commands, then the skills."
  (if-let* (((eq (char-after (agent-shell-completion--input-start)) ?/))
            (source (or (and (buffer-live-p agent-shell-completion--shell-buffer)
                             agent-shell-completion--shell-buffer)
                        (agent-shell--shell-buffer :no-error t :no-create t)))
            ((buffer-live-p source)))
      (let ((here (current-buffer)))
        (with-current-buffer source
          ;; Bound in the session's buffer only, while FN reads it there.
          (let ((agent-shell--state
                 (cons (cons :available-commands
                             (+my/agent-shell--skills-commands
                              (map-elt agent-shell--state :available-commands)))
                       agent-shell--state)))
            (with-current-buffer here
              (funcall fn)))))
    (funcall fn)))

;;; What the agent gets

(defun +my/agent-shell--skill-instruction (skill)
  "What the agent is told for a message starting with SKILL: to read its
SKILL.md (its absolute path) first and follow it; a repository's, where
that repository's other skills are, as it names them by name alone."
  (let ((file (expand-file-name (plist-get skill :file))))
    (if-let* ((repository (plist-get skill :repository)))
        (format "Use the skill %s of the skill repository %s: read %s first and follow it. \
A skill it names by name alone is another of %s's: its NAME/SKILL.md is under %s, \
at any depth (in the / menu as /%sNAME)."
                (plist-get skill :name) repository file repository
                (file-name-as-directory (expand-file-name (plist-get skill :root)))
                (plist-get skill :prefix))
      (format "Use this Emacs config's skill %s: read %s first and follow it."
              (plist-get skill :name) file))))

(defun +my/agent-shell-skill-prompt (prompt)
  "PROMPT as the agent gets it: one starting with /NAME, NAME a skill's in
the / menu (the agent has no command NAME), told to read its SKILL.md
first (`+my/agent-shell--skill-instruction'), then the rest of PROMPT; else
PROMPT."
  (if-let* (((string-match "\\`/\\([[:alnum:]_-]+\\)\\(?:[ \t\n]+\\|\\'\\)" prompt))
            (name (match-string 1 prompt))
            (rest (substring prompt (match-end 0)))
            ((not (+my/agent-shell--agent-command-p name)))
            (skill (seq-find (lambda (skill) (equal (+my/agent-shell--skill-command skill) name))
                             (+my/agent-shell-skills))))
      (concat (+my/agent-shell--skill-instruction skill)
              (unless (string-match-p "\\`[ \t\n]*\\'" rest)
                (concat "\n\n" rest)))
    prompt))

(defun +my/agent-shell-skill-prompt-a (args)
  "`agent-shell--prompt-content-blocks''s ARGS: its prompt, one starting with
a skill, as `+my/agent-shell-skill-prompt' has it."
  (cons (+my/agent-shell-skill-prompt (car args)) (cdr args)))

(advice-add 'agent-shell--command-completion-at-point :around #'+my/agent-shell-skills-completion-a)
(advice-add 'agent-shell--prompt-content-blocks :filter-args #'+my/agent-shell-skill-prompt-a)
