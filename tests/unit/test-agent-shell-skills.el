;;; tests/unit/test-agent-shell-skills.el -*- lexical-binding: t; -*-
;; config/agent-shell/skills.el: this config's skills (skills/NAME/SKILL.md)
;; in a session's / menu as /doom-NAME, after the agent's commands; a message
;; starting with one, sent as "read its SKILL.md first and follow it", then
;; the rest. A skill the agent has a command of the same name for is the
;; agent's. Then the skill repositories' (.agent-skills/FOLDER/): their
;; manifest, every SKILL.md under a folder's skills/ but its :exclude
;; folders, their prefixes, what the agent is told for one. The skills
;; read once, again once a folder comes or goes, or on M-x
;; +my/agent-shell-skills-refresh.
;; The sync: test-agent-shell-skills-sync.el.

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

(+test-load "config/agent-shell")
(require 'agent-shell)

(defun +test-ask--skills (skills)
  "A skills folder made of SKILLS, each (FOLDER . SKILL.md's TEXT, or nil
for none); its path."
  (let ((root (make-temp-file "skills-" t)))
    (pcase-dolist (`(,folder . ,text) skills)
      (let ((dir (expand-file-name folder root)))
        (make-directory dir)
        (when text
          (with-temp-file (expand-file-name "SKILL.md" dir)
            (insert text)))))
    root))

(defconst +test-ask--board
  "---
name: board
description: >-
  Keep a board of notes beside the conversation:
  ideas, open questions.

metadata:
  type: skill
---

# Board
"
  "A skill's SKILL.md, its description folded over lines (YAML's >-).")

(defmacro +test-ask--with-skills (skills &rest body)
  "BODY with this config's skills those of SKILLS (`+test-ask--skills'),
no skill repositories (their folder, a new one, empty), no
.local/skills.eld (in a folder of its own, a new one), nothing read yet."
  (declare (indent 1))
  `(let* ((+my/agent-shell-skills-directory (+test-ask--skills ,skills))
          (+my/agent-shell-skill-repositories-directory
           (file-name-as-directory (make-temp-file "skill-repositories-" t)))
          (+my/agent-shell-skill-repositories-local-manifest
           (expand-file-name "skills.eld" (make-temp-file "local-" t)))
          (+my/agent-shell--skills-cache nil))
     (unwind-protect (progn ,@body)
       (delete-directory +my/agent-shell-skills-directory t)
       (delete-directory +my/agent-shell-skill-repositories-directory t)
       (delete-directory (file-name-directory +my/agent-shell-skill-repositories-local-manifest) t))))

(defmacro +test-ask--in-session (commands &rest body)
  "BODY in a session's buffer whose agent has COMMANDS (ACP's: alists of
name, description)."
  (declare (indent 1))
  `(with-temp-buffer
     (setq-local agent-shell--state (agent-shell--make-state :agent-config nil))
     (map-put! agent-shell--state :available-commands ,commands)
     ,@body))

(defun +test-ask--complete (input session)
  "The / menu at the end of INPUT, typed in a prompt read for SESSION's
buffer (as a queued prompt's): (NAME . ANNOTATION) each, in order; nil
when there's none."
  (with-temp-buffer
    (setq-local agent-shell-completion--shell-buffer session)
    (insert input)
    (when-let* ((capf (agent-shell--command-completion-at-point))
                (annotate (plist-get (nthcdr 3 capf) :annotation-function)))
      (mapcar (lambda (name) (cons name (funcall annotate name)))
              (nth 2 capf)))))

(ert-deftest agent-shell-skills/advised ()
  (should (advice-member-p #'+my/agent-shell-skills-completion-a 'agent-shell--command-completion-at-point))
  (should (advice-member-p #'+my/agent-shell-skill-prompt-a 'agent-shell--prompt-content-blocks)))

(ert-deftest agent-shell-skills/read-from-their-folders ()
  "Each folder with a SKILL.md, by name: its frontmatter's name and
description (folded, quoted, plain), else its folder's name; folders
without one, and hidden ones, left out."
  (+test-ask--with-skills
      `(("zz-board" . ,+test-ask--board)
        ("quoted" . "---\nname: \"quoted\"\ndescription: 'Says: it, quoted.'\n---\n")
        ("plain" . "---\ndescription: Plain, its name the folder's.\n---\n")
        ("none" . "# No frontmatter\n")
        ("empty")
        (".hidden" . "---\nname: hidden\n---\n"))
    (should (equal (mapcar (lambda (skill)
                             (list (plist-get skill :name) (plist-get skill :description)
                                   (file-name-nondirectory
                                    (directory-file-name (file-name-directory (plist-get skill :file))))))
                           (+my/agent-shell-skills))
                   '(("board" "Keep a board of notes beside the conversation: ideas, open questions." "zz-board")
                     ("none" nil "none")
                     ("plain" "Plain, its name the folder's." "plain")
                     ("quoted" "Says: it, quoted." "quoted"))))))

(ert-deftest agent-shell-skills/this-config-s-own ()
  "This config's skills folder: agent-libraries, applescript, brainstorming,
databases, emacs-profiling and writing-style, each with its description."
  (let ((skills (+my/agent-shell-skills)))
    (dolist (name '("agent-libraries" "applescript" "brainstorming" "databases" "emacs-profiling"
                    "writing-style"))
      (let ((skill (seq-find (lambda (skill) (equal (plist-get skill :name) name)) skills)))
        (should skill)
        (should (> (length (plist-get skill :description)) 40))
        (should (file-equal-p (plist-get skill :file)
                              (expand-file-name (format "skills/%s/SKILL.md" name) +test-root)))))))

(ert-deftest agent-shell-skills/writing-style-for-every-agent ()
  "The writing style: its description read whole (one line, a dash in it),
and AGENTS.md, which every agent reads, sends each agent to it."
  (let ((skill (seq-find (lambda (skill) (equal (plist-get skill :name) "writing-style"))
                         (+my/agent-shell-skills))))
    (should (string-prefix-p "How to write issues (Beads) and replies to the user"
                             (plist-get skill :description)))
    (should (string-suffix-p "a note on one, or a reply." (plist-get skill :description))))
  (with-temp-buffer
    (insert-file-contents (expand-file-name "AGENTS.md" +test-root))
    (should (search-forward "[the writing style](skills/writing-style/SKILL.md)" nil t))))

(ert-deftest agent-shell-skills/in-the-slash-menu ()
  "/ at the input's start: the agent's commands, then this config's skills
as /doom-NAME, their description ending (this config); one the agent has
a command of that name for, the agent's only (its bare name isn't). The
session's own list unchanged."
  (+test-ask--with-skills `(("board" . ,+test-ask--board)
                            ("review" . "---\nname: review\ndescription: Ours.\n---\n"))
    (+test-ask--in-session (vector '((name . "doom-review") (description . "Its own. (user)"))
                                   '((name . "board") (description . "A board. (user)"))
                                   '((name . "init") (description . "Write CLAUDE.md.")))
      (should (equal +my/agent-shell-skills-prefix "doom-"))
      (should (equal (+test-ask--complete "/" (current-buffer))
                     '(("doom-review" . "  Its own. (user)")
                       ("board" . "  A board. (user)")
                       ("init" . "  Write CLAUDE.md.")
                       ("doom-board" . "  Keep a board of notes beside the conversation: ideas, open questions. (this config)"))))
      (should (= (length (map-elt agent-shell--state :available-commands)) 3)))))

(ert-deftest agent-shell-skills/in-the-menu-when-the-agent-has-none ()
  "An agent sending no commands (yet): the menu, this config's skills; a
skill without a description, (this config) alone."
  (+test-ask--with-skills `(("board" . ,+test-ask--board) ("bare" . "# Bare\n"))
    (+test-ask--in-session nil
      (should (equal (+test-ask--complete "/doom-b" (current-buffer))
                     '(("doom-bare" . "  (this config)")
                       ("doom-board" . "  Keep a board of notes beside the conversation: ideas, open questions. (this config)"))))
      (should-not (map-elt agent-shell--state :available-commands)))))

(ert-deftest agent-shell-skills/another-prefix-or-none ()
  "`+my/agent-shell-skills-prefix' another (my-): the skills as /my-NAME;
nil or \"\": their names alone, in the menu and sent."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--in-session nil
      (dolist (case '(("my-" "my-board") (nil "board") ("" "board")))
        (let ((+my/agent-shell-skills-prefix (car case))
              (command (cadr case)))
          (ert-info ((format "%S" case))
            (should (equal (mapcar #'car (+test-ask--complete "/" (current-buffer)))
                           (list command)))
            (should (string-prefix-p "Use this Emacs config's skill board: read "
                                     (+my/agent-shell-skill-prompt (concat "/" command " x"))))
            (unless (equal command "board")
              (should (equal (+my/agent-shell-skill-prompt "/board x") "/board x")))))))))

(ert-deftest agent-shell-skills/not-in-the-middle-of-a-message ()
  "A / after text isn't a command (agents read one only first): no menu,
the skills folder not even read."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--in-session nil
      (let ((read 0))
        (cl-letf* ((skills (symbol-function '+my/agent-shell-skills))
                   ((symbol-function '+my/agent-shell-skills)
                    (lambda () (cl-incf read) (funcall skills))))
          (should-not (+test-ask--complete "hello /doom-b" (current-buffer)))
          (should (= read 0)))))))

(ert-deftest agent-shell-skills/sent-as-read-its-skill-md ()
  "A message starting with /doom-NAME, NAME this config's skill: the agent
told to read its SKILL.md (its absolute path) first and follow it, the
rest of the message after; anything else (the skill's bare name too) as
it is."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (let ((told (format "Use this Emacs config's skill board: read %s first and follow it."
                        (expand-file-name "board/SKILL.md" +my/agent-shell-skills-directory))))
      (should (file-name-absolute-p (expand-file-name "board/SKILL.md" +my/agent-shell-skills-directory)))
      (+test-ask--in-session (vector '((name . "init") (description . "Write CLAUDE.md.")))
        (pcase-dolist (`(,prompt ,sent)
                       `(("/doom-board offline sync" ,(concat told "\n\noffline sync"))
                         ("/doom-board" ,told)
                         ("/doom-board  \n" ,told)
                         ("/doom-board\nfirst line\nsecond" ,(concat told "\n\nfirst line\nsecond"))
                         ("/board x" "/board x")
                         ("/doom-boards x" "/doom-boards x")
                         (" /doom-board x" " /doom-board x")
                         ("about /doom-board" "about /doom-board")
                         ("/init" "/init")))
          (ert-info (prompt)
            (should (equal (+my/agent-shell-skill-prompt prompt) sent))))))))

(ert-deftest agent-shell-skills/the-agent-s-command-sent-as-it-is ()
  "The agent having a command of a skill's name in the menu (doom-board):
it's the agent's, sent as typed. Of its bare name (board): the skill's."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--in-session (vector '((name . "doom-board") (description . "Its own. (user)")))
      (should (equal (+my/agent-shell-skill-prompt "/doom-board x") "/doom-board x")))
    (+test-ask--in-session (vector '((name . "board") (description . "Its own. (user)")))
      (should (string-prefix-p "Use this Emacs config's skill board: read "
                               (+my/agent-shell-skill-prompt "/doom-board x"))))))

(ert-deftest agent-shell-skills/what-the-agent-gets ()
  "agent-shell's content blocks for a message starting with a skill: the
text the agent gets is the rewritten one."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--in-session nil
      (let ((blocks (agent-shell--prompt-content-blocks "/doom-board notes app")))
        (should (string-prefix-p "Use this Emacs config's skill board: read "
                                 (map-elt (seq-first blocks) 'text)))
        (should (string-suffix-p "\n\nnotes app"
                                 (mapconcat (lambda (block) (map-elt block 'text)) blocks "")))))))

;; ====== SKILL REPOSITORIES ======

(defun +test-ask--repository (folder files &optional manifest)
  "In the skill repositories' folder: FOLDER made, with FILES, each
\(PATH . TEXT), PATH relative to FOLDER; MANIFEST (text) the manifest's,
when given. FOLDER's path."
  (let ((dir (expand-file-name folder +my/agent-shell-skill-repositories-directory)))
    (pcase-dolist (`(,path . ,text) files)
      (let ((file (expand-file-name path dir)))
        (make-directory (file-name-directory file) t)
        (with-temp-file file (insert text))))
    (when manifest
      (with-temp-file (expand-file-name "skills.eld" +my/agent-shell-skill-repositories-directory)
        (insert manifest)))
    dir))

(defun +test-ask--local-manifest (text)
  "Your manifest, .local/skills.eld, TEXT."
  (with-temp-file +my/agent-shell-skill-repositories-local-manifest
    (insert text)))

(defun +test-ask--skill-md (name &optional description)
  "A SKILL.md naming its skill NAME, with DESCRIPTION."
  (format "---\nname: %s\n%s---\n\n# %s\n" name
          (if description (format "description: %s\n" description) "")
          name))

(defun +test-ask--commands ()
  "The skills in the / menu, as `+my/agent-shell-skills' has them: their
names there."
  (mapcar #'+my/agent-shell--skill-command (+my/agent-shell-skills)))

(ert-deftest agent-shell-skills/the-committed-manifest ()
  "The manifest committed, .agent-skills/skills.eld: Matt Pocock's skills,
named matt-NAME in the / menu, their in-progress/, misc/ and deprecated/
folders left out. The rest of .agent-skills/ (the repositories) kept out
of git."
  (let ((+my/agent-shell-skill-repositories-directory (expand-file-name ".agent-skills/" +test-root)))
    (should (equal (+my/agent-shell-skills-manifest)
                   '(("mattpocock" :url "https://github.com/mattpocock/skills"
                      :branch "main"
                      :prefix "matt-"
                      :exclude ("in-progress/" "misc/" "deprecated/")))))
    (pcase-let ((`((,folder . ,properties)) (+my/agent-shell-skills-manifest)))
      (should (equal (+my/agent-shell--skill-repository-prefix folder properties) "matt-"))))
  (should (equal +my/agent-shell-skill-repositories-directory (expand-file-name ".agent-skills/" doom-user-dir)))
  (let ((default-directory +test-root))
    (should (zerop (call-process "git" nil nil nil "check-ignore" "-q" ".agent-skills/mattpocock/skills/x/SKILL.md")))
    (should (zerop (call-process "git" nil nil nil "check-ignore" "-q" ".agent-skills/other")))
    (should (= (call-process "git" nil nil nil "check-ignore" "-q" ".agent-skills/skills.eld") 1))
    (should (zerop (call-process "git" nil nil nil "ls-files" "--error-unmatch" ".agent-skills/skills.eld")))))

(ert-deftest agent-shell-skills/manifest-read ()
  "The manifest's entries, each (NAME . PROPERTIES), NAME a symbol or a
string; none (no manifest, an empty one, comments alone): nil. One that
can't be read: an error saying which file and why."
  (+test-ask--with-skills nil
    (let ((manifest (expand-file-name "skills.eld" +my/agent-shell-skill-repositories-directory)))
      (should-not (+my/agent-shell-skills-manifest))
      (pcase-dolist (`(,text ,entries)
                     '(("" nil)
                       (";; Nothing yet.\n" nil)
                       ("()" nil)
                       (";; Two.\n((acme :url \"u\" :prefix \"ac-\") (\"other\"))\n;; End.\n"
                        (("acme" :url "u" :prefix "ac-") ("other")))))
        (with-temp-file manifest (insert text))
        (ert-info (text)
          (should (equal (+my/agent-shell-skills-manifest) entries))))
      (dolist (text '("((acme :url" "(acme :url \"u\")" "((acme :url))" "((acme :url \"u\")) (more)"
                      "((1 :url \"u\"))" "acme"))
        (with-temp-file manifest (insert text))
        (ert-info (text)
          (should (string-match-p "skills\\.eld: " (cadr (should-error (+my/agent-shell-skills-manifest))))))))))

(ert-deftest agent-shell-skills/local-manifest-where ()
  "Your manifest is .local/skills.eld, in the folder .local/ is read in
\(`+my/local-root'), kept out of git with the rest of .local/."
  (should (equal +my/agent-shell-skill-repositories-local-manifest
                 (expand-file-name ".local/skills.eld" +my/local-root)))
  (let ((default-directory +test-root))
    (should (zerop (call-process "git" nil nil nil "check-ignore" "-q" ".local/skills.eld")))))

(ert-deftest agent-shell-skills/local-manifest-merged-by-name ()
  "The manifest is .agent-skills/skills.eld's entries, then
.local/skills.eld's, merged by name: none of yours, the committed ones as
they are; one of yours with a committed one's name, that whole entry
replaced, in its place; one with a new name, added after. Yours alone,
yours."
  (+test-ask--with-skills nil
    (let ((committed "((mattpocock :url \"https://github.com/mattpocock/skills\" :branch \"main\"
              :exclude (\"in-progress/\" \"misc/\" \"deprecated/\"))
 (other :url \"o\"))"))
      (+test-ask--repository "mattpocock" nil committed)
      (should (equal (+my/agent-shell-skills-manifest)
                     '(("mattpocock" :url "https://github.com/mattpocock/skills" :branch "main"
                        :exclude ("in-progress/" "misc/" "deprecated/"))
                       ("other" :url "o"))))
      (+test-ask--local-manifest ";; Nothing of mine yet.\n")
      (should (equal (mapcar #'car (+my/agent-shell-skills-manifest)) '("mattpocock" "other")))
      (+test-ask--local-manifest "((mattpocock                                  ; replaces the committed entry
  :url \"https://github.com/mattpocock/skills\"
  :exclude (\"in-progress/\" \"deprecated/\"))     ; misc/ loaded for you
 (mine
  :url \"git@github.com:jo/skills.git\"))        ; your own, cloned into .agent-skills/mine/
")
      (should (equal (+my/agent-shell-skills-manifest)
                     '(("mattpocock" :url "https://github.com/mattpocock/skills"
                        :exclude ("in-progress/" "deprecated/"))
                       ("other" :url "o")
                       ("mine" :url "git@github.com:jo/skills.git"))))
      (let ((+my/agent-shell-skill-repositories-local-manifest nil))
        (should (equal (mapcar #'car (+my/agent-shell-skills-manifest)) '("mattpocock" "other"))))
      (delete-file (expand-file-name "skills.eld" +my/agent-shell-skill-repositories-directory))
      (should (equal (mapcar #'car (+my/agent-shell-skills-manifest)) '("mattpocock" "mine"))))))

(ert-deftest agent-shell-skills/read-again-once-a-manifest-is-saved ()
  "The skills are read again once a manifest is saved, either: yours
added, changed or deleted, the committed one changed."
  (+test-ask--with-skills nil
    (let ((later 0))
      (cl-flet ((saved (file)
                  ;; Its time moved on: a disk's may count whole seconds.
                  (set-file-times file (time-add (current-time) (cl-incf later)))))
        (+test-ask--repository "acme" `(("skills/eng/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd"))))
        (should (equal (+test-ask--commands) '("acme-tdd")))
        (+test-ask--local-manifest "((acme :prefix \"ac-\"))")
        (should (equal (+test-ask--commands) '("ac-tdd")))
        (+test-ask--local-manifest "((acme :prefix \"a-\"))")
        (saved +my/agent-shell-skill-repositories-local-manifest)
        (should (equal (+test-ask--commands) '("a-tdd")))
        (delete-file +my/agent-shell-skill-repositories-local-manifest)
        (should (equal (+test-ask--commands) '("acme-tdd")))
        (let ((committed (expand-file-name "skills.eld" +my/agent-shell-skill-repositories-directory)))
          (with-temp-file committed (insert "((acme :prefix \"c-\"))"))
          (saved committed)
          (should (equal (+test-ask--commands) '("c-tdd"))))))))

(ert-deftest agent-shell-skills/local-manifest-broken ()
  "A .local/skills.eld that can't be read: the manifest an error naming
it; for the / menu, said once, the committed entries in force."
  (+test-ask--with-skills nil
    (+test-ask--repository "acme" `(("skills/eng/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd")))
                           "((acme :url \"u\" :prefix \"ac-\"))")
    (+test-ask--local-manifest "((acme :prefix \"mine-\")")
    (should (string-match-p "\\`.*/skills\\.eld: "
                            (cadr (should-error (+my/agent-shell-skills-manifest)))))
    (should (string-prefix-p (abbreviate-file-name +my/agent-shell-skill-repositories-local-manifest)
                             (cadr (should-error (+my/agent-shell-skills-manifest)))))
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (&rest args) (push (apply #'format args) said))))
        (should (equal (+test-ask--commands) '("ac-tdd")))
        (should (equal (+test-ask--commands) '("ac-tdd"))))
      (should (= (length said) 1)))))

(ert-deftest agent-shell-skills/local-manifest-in-the-menu ()
  "A repository of .local/skills.eld's in the / menu with its own :prefix;
a committed one yours replaces loaded with your :prefix and :exclude, not
the committed one's; the others as the committed manifest has them."
  (+test-ask--with-skills nil
    (+test-ask--repository "mattpocock" `(("skills/engineering/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd"))
                                          ("skills/misc/odd/SKILL.md" . ,(+test-ask--skill-md "odd"))
                                          ("skills/in-progress/draft/SKILL.md" . ,(+test-ask--skill-md "draft"))))
    (+test-ask--repository "other" `(("skills/x/SKILL.md" . ,(+test-ask--skill-md "x"))
                                     ("skills/old/y/SKILL.md" . ,(+test-ask--skill-md "y"))))
    (+test-ask--repository "mine" `(("skills/z/SKILL.md" . ,(+test-ask--skill-md "z")))
                           "((mattpocock :url \"u\" :exclude (\"in-progress/\" \"misc/\"))
 (other :url \"o\" :exclude (\"old/\")))")
    (should (equal (+test-ask--commands) '("mattpocock-tdd" "mine-z" "other-x")))
    (+test-ask--local-manifest "((mattpocock :url \"u\" :prefix \"mp-\" :exclude (\"in-progress/\"))
 (mine :url \"m\" :prefix \"my-\"))")
    (+my/agent-shell-skills-refresh t)
    (should (equal (+test-ask--commands) '("mp-odd" "mp-tdd" "my-z" "other-x")))))

(ert-deftest agent-shell-skills/repository-every-skill-md-under-skills ()
  "A repository's skills: every SKILL.md under its skills/, at any depth
\(grouped by category, or not), by name; not those in its :exclude folders
\(relative to skills/, with a / or without), in hidden folders, or outside
skills/."
  (+test-ask--with-skills nil
    (+test-ask--repository
     "acme"
     `(("skills/engineering/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd" "Test first."))
       ("skills/productivity/grilling/SKILL.md" . ,(+test-ask--skill-md "grilling"))
       ("skills/engineering/deep/er/nested/SKILL.md" . ,(+test-ask--skill-md "nested"))
       ("skills/top/SKILL.md" . "# No frontmatter: its folder's name\n")
       ("skills/in-progress/draft/SKILL.md" . ,(+test-ask--skill-md "draft"))
       ("skills/misc/odd/SKILL.md" . ,(+test-ask--skill-md "odd"))
       ("skills/engineering/old/SKILL.md" . ,(+test-ask--skill-md "old"))
       ("skills/.hidden/secret/SKILL.md" . ,(+test-ask--skill-md "secret"))
       ("skills/engineering/tdd/reference.md" . "Not a skill.\n")
       ("docs/elsewhere/SKILL.md" . ,(+test-ask--skill-md "elsewhere"))
       ("SKILL.md" . ,(+test-ask--skill-md "root")))
     "((acme :url \"u\" :exclude (\"in-progress/\" \"misc\" \"engineering/old/\")))")
    (let ((root (file-name-as-directory
                 (expand-file-name "acme/skills" +my/agent-shell-skill-repositories-directory))))
      (should (equal (mapcar (lambda (skill)
                               (list (plist-get skill :name)
                                     (file-relative-name (plist-get skill :file) root)
                                     (plist-get skill :description)))
                             (+my/agent-shell-skills))
                     '(("grilling" "productivity/grilling/SKILL.md" nil)
                       ("nested" "engineering/deep/er/nested/SKILL.md" nil)
                       ("tdd" "engineering/tdd/SKILL.md" "Test first.")
                       ("top" "top/SKILL.md" nil))))
      (dolist (skill (+my/agent-shell-skills))
        (should (equal (plist-get skill :repository) "acme"))
        (should (equal (plist-get skill :root) root))
        (should (file-name-absolute-p (plist-get skill :file)))))))

(ert-deftest agent-shell-skills/repository-prefixes ()
  "Each folder of .agent-skills/ is a repository, its manifest's or cloned by
hand: its skills' prefix its name and a -, or its manifest's :prefix (nil:
none); a folder's name's characters agent-shell doesn't complete after a /,
a - each. This config's skills first, then the repositories, by folder."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--repository "mattpocock" `(("skills/eng/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd"))))
    (+test-ask--repository "by-hand" `(("skills/x/SKILL.md" . ,(+test-ask--skill-md "x"))))
    (+test-ask--repository "my.repo" `(("skills/y/SKILL.md" . ,(+test-ask--skill-md "y"))))
    (+test-ask--repository "short" `(("skills/z/SKILL.md" . ,(+test-ask--skill-md "z"))))
    (+test-ask--repository "bare" `(("skills/w/SKILL.md" . ,(+test-ask--skill-md "w")))
                           "((mattpocock :url \"u\") (short :url \"v\" :prefix \"s-\") (bare :prefix nil))")
    (make-directory (expand-file-name "empty" +my/agent-shell-skill-repositories-directory))
    (should (equal (+test-ask--commands)
                   '("doom-board" "w" "by-hand-x" "mattpocock-tdd" "my-repo-y" "s-z")))))

(ert-deftest agent-shell-skills/repositories-in-the-slash-menu ()
  "The / menu: the agent's commands, this config's skills, then the
repositories', each its description ending with its folder's name; one the
agent has a command of that name for, the agent's only."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--repository "acme" `(("skills/eng/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd" "Test first."))
                                    ("skills/eng/bare/SKILL.md" . ,(+test-ask--skill-md "bare"))
                                    ("skills/eng/review/SKILL.md" . ,(+test-ask--skill-md "review" "Ours."))))
    (+test-ask--in-session (vector '((name . "acme-review") (description . "Its own. (user)")))
      (should (equal (+test-ask--complete "/" (current-buffer))
                     '(("acme-review" . "  Its own. (user)")
                       ("doom-board" . "  Keep a board of notes beside the conversation: ideas, open questions. (this config)")
                       ("acme-bare" . "  (acme)")
                       ("acme-tdd" . "  Test first. (acme)"))))
      (should (equal (all-completions "acme-t" (mapcar #'car (+test-ask--complete "/acme-t" (current-buffer))))
                     '("acme-tdd"))))))

(ert-deftest agent-shell-skills/repository-skill-sent-with-where-the-others-are ()
  "A message starting with /acme-tdd: the agent told to read its SKILL.md
\(its absolute path, in the folder of the repositories: the main
checkout's) first and follow it, and where the repository's other skills
are and their prefix in the menu, as its skills name each other by name
alone; then the rest of the message."
  (+test-ask--with-skills nil
    (let* ((dir (+test-ask--repository "acme" `(("skills/eng/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd"))
                                                ("skills/pro/grilling/SKILL.md" . ,(+test-ask--skill-md "grilling")))
                                       "((acme :url \"u\" :prefix \"ac-\"))"))
           (told (format "Use the skill tdd of the skill repository acme: read %s first and follow it. \
A skill it names by name alone is another of acme's: its NAME/SKILL.md is under %s, \
at any depth (in the / menu as /ac-NAME)."
                         (expand-file-name "skills/eng/tdd/SKILL.md" dir)
                         (file-name-as-directory (expand-file-name "skills" dir)))))
      (should (file-name-absolute-p dir))
      (+test-ask--in-session nil
        (pcase-dolist (`(,prompt ,sent)
                       `(("/ac-tdd add a parser" ,(concat told "\n\nadd a parser"))
                         ("/ac-tdd" ,told)
                         ("/acme-tdd x" "/acme-tdd x")
                         ("/tdd x" "/tdd x")))
          (ert-info (prompt)
            (should (equal (+my/agent-shell-skill-prompt prompt) sent))))
        (let ((blocks (agent-shell--prompt-content-blocks "/ac-grilling my plan")))
          (should (string-prefix-p "Use the skill grilling of the skill repository acme: read "
                                   (map-elt (seq-first blocks) 'text))))))))

(ert-deftest agent-shell-skills/a-broken-manifest-leaves-the-menu ()
  "A manifest that can't be read: said once, the repositories' skills
there still, each with its folder's prefix."
  (+test-ask--with-skills nil
    (+test-ask--repository "acme" `(("skills/eng/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd")))
                           "((acme :url \"u\" :prefix \"ac-\")")
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (&rest args) (push (apply #'format args) said))))
        (should (equal (+test-ask--commands) '("acme-tdd")))
        (should (equal (+test-ask--commands) '("acme-tdd"))))
      (should (= (length said) 1))
      (should (string-match-p "\\`Skill repositories: .*skills\\.eld: " (car said))))))

(ert-deftest agent-shell-skills/read-once ()
  "The skills are read once, not on each / completion: again once a folder
is added to or removed from skills/ or .agent-skills/ (cloned there by
hand), or on M-x +my/agent-shell-skills-refresh (a SKILL.md changed)."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (let ((reads 0)
          (later 0))
      (cl-letf* ((frontmatter (symbol-function '+my/agent-shell--skill-frontmatter))
                 ((symbol-function '+my/agent-shell--skill-frontmatter)
                  (lambda (file) (cl-incf reads) (funcall frontmatter file))))
        (cl-flet ((touch (dir)
                    ;; Its time moved on: a disk's may count whole seconds.
                    (set-file-times dir (time-add (current-time) (cl-incf later)))))
          (+test-ask--in-session nil
            (dotimes (_ 3) (should (equal (mapcar #'car (+test-ask--complete "/" (current-buffer)))
                                          '("doom-board"))))
            (should (= reads 1))
            (should (equal (+my/agent-shell-skill-prompt "/doom-board")
                           (format "Use this Emacs config's skill board: read %s first and follow it."
                                   (expand-file-name "board/SKILL.md" +my/agent-shell-skills-directory))))
            (should (= reads 1))
            ;; A repository cloned by hand.
            (+test-ask--repository "acme" `(("skills/eng/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd"))))
            (touch +my/agent-shell-skill-repositories-directory)
            (should (equal (+test-ask--commands) '("doom-board" "acme-tdd")))
            (should (= reads 3))
            ;; A skill of this config's added.
            (let ((dir (expand-file-name "new" +my/agent-shell-skills-directory)))
              (make-directory dir)
              (with-temp-file (expand-file-name "SKILL.md" dir) (insert (+test-ask--skill-md "new"))))
            (touch +my/agent-shell-skills-directory)
            (should (equal (+test-ask--commands) '("doom-board" "doom-new" "acme-tdd")))
            (should (= reads 6))
            ;; A SKILL.md changed: as it was until refreshed.
            (with-temp-file (expand-file-name "acme/skills/eng/tdd/SKILL.md"
                                              +my/agent-shell-skill-repositories-directory)
              (insert (+test-ask--skill-md "tdd2")))
            (should (equal (+test-ask--commands) '("doom-board" "doom-new" "acme-tdd")))
            (should (= reads 6))
            (let (said)
              (cl-letf (((symbol-function 'message) (lambda (&rest args) (push (apply #'format args) said))))
                (call-interactively #'+my/agent-shell-skills-refresh))
              (should (equal said '("Skills: 2 of this config's, 1 from other repositories"))))
            (should (equal (+test-ask--commands) '("doom-board" "doom-new" "acme-tdd2")))
            (should (= reads 9))))))))

(ert-deftest agent-shell-skills/repository-one-folder-excluded ()
  "A manifest's :exclude one folder, a string: that folder left out."
  (+test-ask--with-skills nil
    (+test-ask--repository "acme" `(("skills/eng/tdd/SKILL.md" . ,(+test-ask--skill-md "tdd"))
                                    ("skills/misc/odd/SKILL.md" . ,(+test-ask--skill-md "odd")))
                           "((acme :url \"u\" :exclude \"misc/\"))")
    (should (equal (+test-ask--commands) '("acme-tdd")))))
