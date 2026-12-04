;;; tests/unit/test-agent-shell-skills.el -*- lexical-binding: t; -*-
;; config/agent-shell/skills.el: this config's skills (skills/NAME/SKILL.md)
;; in a session's / menu, after the agent's commands; a message starting
;; with one, sent as "read its SKILL.md first and follow it", then the rest.
;; A skill the agent has a command of the same name for is the agent's.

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
  "This config's skills folder: brainstorm-board and emacs-profiling, each
with its description."
  (let ((skills (+my/agent-shell-skills)))
    (dolist (name '("brainstorm-board" "emacs-profiling"))
      (let ((skill (seq-find (lambda (skill) (equal (plist-get skill :name) name)) skills)))
        (should skill)
        (should (> (length (plist-get skill :description)) 40))
        (should (file-equal-p (plist-get skill :file)
                              (expand-file-name (format "skills/%s/SKILL.md" name) +test-root)))))))

(ert-deftest agent-shell-skills/in-the-slash-menu ()
  "/ at the input's start: the agent's commands, then this config's skills,
their description ending (this config); one the agent has a command of the
same name for, the agent's only. The session's own list unchanged."
  (+test-ask--with-skills `(("board" . ,+test-ask--board)
                            ("review" . "---\nname: review\ndescription: Ours.\n---\n"))
    (+test-ask--in-session (vector '((name . "review") (description . "Review a diff. (user)"))
                                   '((name . "init") (description . "Write CLAUDE.md.")))
      (should (equal (+test-ask--complete "/" (current-buffer))
                     '(("review" . "  Review a diff. (user)")
                       ("init" . "  Write CLAUDE.md.")
                       ("board" . "  Keep a board of notes beside the conversation: ideas, open questions. (this config)"))))
      (should (= (length (map-elt agent-shell--state :available-commands)) 2)))))

(ert-deftest agent-shell-skills/in-the-menu-when-the-agent-has-none ()
  "An agent sending no commands (yet): the menu, this config's skills; a
skill without a description, (this config) alone."
  (+test-ask--with-skills `(("board" . ,+test-ask--board) ("bare" . "# Bare\n"))
    (+test-ask--in-session nil
      (should (equal (+test-ask--complete "/b" (current-buffer))
                     '(("bare" . "  (this config)")
                       ("board" . "  Keep a board of notes beside the conversation: ideas, open questions. (this config)"))))
      (should-not (map-elt agent-shell--state :available-commands)))))

(ert-deftest agent-shell-skills/not-in-the-middle-of-a-message ()
  "A / after text isn't a command (agents read one only first): no menu,
the skills folder not even read."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--in-session nil
      (let ((read 0))
        (cl-letf* ((skills (symbol-function '+my/agent-shell-skills))
                   ((symbol-function '+my/agent-shell-skills)
                    (lambda () (cl-incf read) (funcall skills))))
          (should-not (+test-ask--complete "hello /b" (current-buffer)))
          (should (= read 0)))))))

(ert-deftest agent-shell-skills/sent-as-read-its-skill-md ()
  "A message starting with /NAME, NAME this config's skill: the agent told
to read its SKILL.md (its absolute path) first and follow it, the rest of
the message after; anything else as it is."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (let ((told (format "Use this Emacs config's skill board: read %s first and follow it."
                        (expand-file-name "board/SKILL.md" +my/agent-shell-skills-directory))))
      (should (file-name-absolute-p (expand-file-name "board/SKILL.md" +my/agent-shell-skills-directory)))
      (+test-ask--in-session (vector '((name . "init") (description . "Write CLAUDE.md.")))
        (pcase-dolist (`(,prompt ,sent)
                       `(("/board offline sync" ,(concat told "\n\noffline sync"))
                         ("/board" ,told)
                         ("/board  \n" ,told)
                         ("/board\nfirst line\nsecond" ,(concat told "\n\nfirst line\nsecond"))
                         ("/boards x" "/boards x")
                         (" /board x" " /board x")
                         ("about /board" "about /board")
                         ("/init" "/init")))
          (ert-info (prompt)
            (should (equal (+my/agent-shell-skill-prompt prompt) sent))))))))

(ert-deftest agent-shell-skills/the-agent-s-command-sent-as-it-is ()
  "The agent having a command of a skill's name: /NAME is the agent's,
sent as typed."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--in-session (vector '((name . "board") (description . "Its own. (user)")))
      (should (equal (+my/agent-shell-skill-prompt "/board x") "/board x")))))

(ert-deftest agent-shell-skills/what-the-agent-gets ()
  "agent-shell's content blocks for a message starting with a skill: the
text the agent gets is the rewritten one."
  (+test-ask--with-skills `(("board" . ,+test-ask--board))
    (+test-ask--in-session nil
      (let ((blocks (agent-shell--prompt-content-blocks "/board notes app")))
        (should (string-prefix-p "Use this Emacs config's skill board: read "
                                 (map-elt (seq-first blocks) 'text)))
        (should (string-suffix-p "\n\nnotes app"
                                 (mapconcat (lambda (block) (map-elt block 'text)) blocks "")))))))
