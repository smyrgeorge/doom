;;; tests/unit/test-agent-shell-skills.el -*- lexical-binding: t; -*-
;; config/agent-shell/skills.el: this config's skills (skills/NAME/SKILL.md)
;; in a session's / menu as /doom-NAME, after the agent's commands; a message
;; starting with one, sent as "read its SKILL.md first and follow it", then
;; the rest. A skill the agent has a command of the same name for is the
;; agent's.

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
  "BODY with this config's skills those of SKILLS (`+test-ask--skills')."
  (declare (indent 1))
  `(let ((+my/agent-shell-skills-directory (+test-ask--skills ,skills)))
     (unwind-protect (progn ,@body)
       (delete-directory +my/agent-shell-skills-directory t))))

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
