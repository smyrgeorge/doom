;;; $DOOMDIR/config/agent-shell/skills.el -*- lexical-binding: t; -*-
;; This config's skills (skills/NAME/SKILL.md) in a session's / menu, for
;; any agent. Loaded from config/agent-shell.el.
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

(defvar +my/agent-shell-skills-directory (expand-file-name "skills/" doom-user-dir)
  "Where this config's skills are: a folder each, its SKILL.md in it.")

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

(defun +my/agent-shell-skills ()
  "This config's skills, by name: each a plist, :name (its frontmatter's,
else its folder's), :description (or nil) and :file, its SKILL.md."
  (let (skills)
    (when (file-directory-p +my/agent-shell-skills-directory)
      (dolist (dir (directory-files +my/agent-shell-skills-directory t "\\`[^.]"))
        (let ((file (expand-file-name "SKILL.md" dir)))
          (when (file-readable-p file)
            (let ((meta (+my/agent-shell--skill-frontmatter file)))
              (push (list :name (or (car meta) (file-name-nondirectory dir))
                          :description (cdr meta)
                          :file file)
                    skills))))))
    (sort skills (lambda (a b) (string< (plist-get a :name) (plist-get b :name))))))

(defun +my/agent-shell--skill-command (skill)
  "SKILL's name in the / menu: its name after `+my/agent-shell-skills-prefix'."
  (concat +my/agent-shell-skills-prefix (plist-get skill :name)))

(defun +my/agent-shell--agent-command-p (name &optional commands)
  "Whether the agent has a command NAME: in COMMANDS, else the current
session's."
  (seq-some (lambda (command) (equal (map-elt command 'name) name))
            (or commands (map-elt agent-shell--state :available-commands))))

(defun +my/agent-shell--skills-commands (commands)
  "COMMANDS (the agent's, as ACP sends them), then this config's skills it
has none of the same name for, as commands."
  (append commands
          (cl-loop for skill in (+my/agent-shell-skills)
                   for name = (+my/agent-shell--skill-command skill)
                   unless (+my/agent-shell--agent-command-p name commands)
                   collect `((name . ,name)
                             (description . ,(string-join
                                              (delq nil (list (plist-get skill :description)
                                                              "(this config)"))
                                              " "))))))

(defun +my/agent-shell-skills-completion-a (fn)
  "`agent-shell--command-completion-at-point' (FN): with the input starting
with a /, the agent's commands, then this config's skills."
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

(defun +my/agent-shell-skill-prompt (prompt)
  "PROMPT as the agent gets it: one starting with /NAME, NAME a skill of this
config's in the / menu (the agent has no command NAME), told to read its
SKILL.md first, then the rest of PROMPT; else PROMPT."
  (if-let* (((string-match "\\`/\\([[:alnum:]_-]+\\)\\(?:[ \t\n]+\\|\\'\\)" prompt))
            (name (match-string 1 prompt))
            (rest (substring prompt (match-end 0)))
            ((not (+my/agent-shell--agent-command-p name)))
            (skill (seq-find (lambda (skill) (equal (+my/agent-shell--skill-command skill) name))
                             (+my/agent-shell-skills))))
      (concat (format "Use this Emacs config's skill %s: read %s first and follow it."
                      (plist-get skill :name) (expand-file-name (plist-get skill :file)))
              (unless (string-match-p "\\`[ \t\n]*\\'" rest)
                (concat "\n\n" rest)))
    prompt))

(defun +my/agent-shell-skill-prompt-a (args)
  "`agent-shell--prompt-content-blocks''s ARGS: its prompt, one starting with
a skill of this config's, as `+my/agent-shell-skill-prompt' has it."
  (cons (+my/agent-shell-skill-prompt (car args)) (cdr args)))

(advice-add 'agent-shell--command-completion-at-point :around #'+my/agent-shell-skills-completion-a)
(advice-add 'agent-shell--prompt-content-blocks :filter-args #'+my/agent-shell-skill-prompt-a)
