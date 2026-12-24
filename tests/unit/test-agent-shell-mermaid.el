;;; tests/unit/test-agent-shell-mermaid.el -*- lexical-binding: t; -*-
;; config/agent-shell/mermaid.el: ```mermaid blocks in Claude Code's replies
;; drawn as diagrams. A reply rendered as agent-shell renders it
;; (`agent-shell-markdown-replace-markup', its renderers' hook): a closed
;; block's source in its place, its Markdown kept (copying), the diagram
;; shown once the stand-in mmdc drew it; one streaming left as it is; an
;; error or no mmdc: the source and the message; a theme switch draws again;
;; resized as agent-shell's images; nothing in a terminal or without
;; config/mermaid.el; what Claude is told.

(defvar doom-disabled-packages nil)     ; `use-package!' reads it (Doom's)
(+test-load "config/agent-shell" "config/emacs" "config/webkit" "config/mermaid")
(require 'agent-shell)
(require 'mermaid-mode)                 ; autoloaded in Doom: blocks highlighted
(load (expand-file-name "../helper-mermaid" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-as-mermaid (&rest body)
  "BODY in a GUI (faked: images made, not drawn), the stand-in mmdc and a
stand-in theme, in a buffer shown in the selected window."
  (declare (indent 0))
  `(+test-mermaid--with-mmdc
     (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t))
               ((symbol-function 'image-type-available-p) (lambda (&rest _) t))
               ((symbol-function 'image-flush) #'ignore))
       (+test-mermaid--theme +test-mermaid--dark
         (with-current-buffer (get-buffer-create "*test agent-shell mermaid*")
           (let ((inhibit-read-only t)) (erase-buffer))
           (switch-to-buffer (current-buffer))
           (unwind-protect (progn ,@body)
             (kill-buffer)))))))

(defconst +test-as-mermaid--reply
  "Here:\n\n```mermaid\nflowchart TD\n    A --> B\n```\n\nDone.\n"
  "A reply with a diagram.")

(defun +test-as-mermaid--render (text)
  "TEXT appended, the buffer rendered as agent-shell renders a reply."
  (goto-char (point-max))
  (insert text)
  (agent-shell-markdown-replace-markup))

(defun +test-as-mermaid--stream (chunk &optional create-new)
  "CHUNK streamed into the buffer as agent-shell streams a reply: appended to
its fragment (a new one with CREATE-NEW), the fragment's body rendered."
  (let ((inhibit-read-only t))
    (when-let* ((range (agent-shell-ui-update-fragment
                        (agent-shell-ui-make-fragment-model
                         :namespace-id "1" :block-id "1-agent_message_chunk" :body chunk)
                        :append t :create-new create-new :navigation 'never :no-undo t))
                (start (map-nested-elt range '(:body :start)))
                (end (map-nested-elt range '(:body :end))))
      (save-restriction
        (narrow-to-region start end)
        (agent-shell--render-markdown)))))

(defun +test-as-mermaid--region ()
  "The buffer's diagram: (START END . SOURCE), or nil."
  (car (+my/agent-shell-mermaid--regions)))

(defun +test-as-mermaid--display ()
  (when-let* ((region (+test-as-mermaid--region)))
    (get-text-property (car region) 'display)))

(defun +test-as-mermaid--drawn-p ()
  (eq (car-safe (+test-as-mermaid--display)) 'image))

(ert-deftest agent-shell-mermaid/registered ()
  (should (memq #'+my/agent-shell-mermaid-render agent-shell-markdown-render-functions))
  (should (memq #'+my/agent-shell-mermaid-theme-h +my/mermaid-theme-hook))
  (should (memq #'+my/agent-shell-mermaid-context +my/agent-shell-context-functions)))

(ert-deftest agent-shell-mermaid/a-closed-block-drawn ()
  (+test-as-mermaid
    (+test-as-mermaid--render +test-as-mermaid--reply)
    (pcase-let ((`(,start ,end . ,source) (+test-as-mermaid--region)))
      ;; Its source in its place, highlighted, frozen; the fences gone.
      (should (equal source "flowchart TD\n    A --> B"))
      (should (equal (buffer-substring-no-properties start end) "flowchart TD\n    A --> B"))
      (should (memq 'font-lock-keyword-face (ensure-list (get-text-property start 'face))))
      (should (get-text-property start 'agent-shell-markdown-frozen))
      (should-not (string-search "```" (buffer-string)))
      ;; Its Markdown kept: copied, the reply as it came.
      (should (equal (agent-shell-markdown-reconstruct (point-min) (point-max)) +test-as-mermaid--reply)))
    ;; Drawn in the background, then shown over its source.
    (should-not (+test-as-mermaid--drawn-p))
    (should (+test-mermaid--wait #'+test-as-mermaid--drawn-p))
    (let ((image (+test-as-mermaid--display)))
      (should (file-in-directory-p (image-property image :file) +my/mermaid-cache-directory))
      (should (string-search "flowchart TD" (+test-mermaid--text (image-property image :file))))
      (should (integerp (image-property image :max-width))))
    ;; The line after it isn't drawn over.
    (pcase-let ((`(,_ ,end . ,_) (+test-as-mermaid--region)))
      (should (eq (char-after end) ?\n))
      (should-not (get-text-property end 'display)))
    (should (string-search "Done." (buffer-string)))))

(ert-deftest agent-shell-mermaid/streamed-text-after-the-diagram-after-it ()
  "A reply streamed as agent-shell streams it (its fragment appended to, then
rendered): text, a diagram, more text stay in that order, copied too; the
diagram is the reply's (its block, read-only, indented as it); the
fragment's block found as before, the whole reply."
  (+test-as-mermaid
    (setq-local major-mode 'agent-shell-mode)
    (+test-as-mermaid--stream "Here is a diagram:\n\n```mermaid\nflowchart TD\n    A --> B\n```\n" t)
    (should (+test-as-mermaid--region))
    (should (agent-shell-ui--cached-block "1-1-agent_message_chunk"))
    (+test-as-mermaid--stream "\nAnd text after it.\n")
    (pcase-let* ((`(,start ,end . ,_) (+test-as-mermaid--region))
                 (before (save-excursion (goto-char (point-min)) (search-forward "Here is") (match-beginning 0)))
                 (after (save-excursion (goto-char (point-min)) (search-forward "And text") (match-beginning 0))))
      (should (< before start end after))
      ;; The reply's own properties on it.
      (dolist (pos (list start (1- end) end))
        (should (equal (map-elt (get-text-property pos 'agent-shell-ui-state) :qualified-id)
                       "1-1-agent_message_chunk"))
        (should (eq (get-text-property pos 'agent-shell-ui-section) 'body))
        (should (get-text-property pos 'read-only))
        (should (equal (get-text-property pos 'line-prefix) "  ")))
      (should-error (save-excursion (goto-char start) (delete-char 1)) :type 'text-read-only)
      ;; The block: the whole reply.
      (let ((range (agent-shell-ui--block-range :position before)))
        (should (<= (map-elt range :start) before))
        (should (> (map-elt range :end) after)))
      ;; Copied: in its order.
      (let ((markdown (agent-shell-markdown-reconstruct (point-min) (point-max))))
        (should (< (string-search "Here is" markdown) (string-search "```mermaid" markdown)
                   (string-search "And text" markdown)))))
    (should (+test-mermaid--wait #'+test-as-mermaid--drawn-p))
    (let ((inhibit-read-only t)) (erase-buffer))))

(ert-deftest agent-shell-mermaid/streaming-left-until-closed ()
  (+test-as-mermaid
    (+test-as-mermaid--render "Here:\n\n```mermaid\nflowchart TD\n")
    (should-not (+test-as-mermaid--region))
    (should (string-search "```mermaid\nflowchart TD" (buffer-string)))
    (+test-as-mermaid--render "    A --> B\n```\n")
    (should (equal (cddr (+test-as-mermaid--region)) "flowchart TD\n    A --> B"))
    (should (+test-mermaid--wait #'+test-as-mermaid--drawn-p))))

(ert-deftest agent-shell-mermaid/drawn-already-at-once ()
  (+test-as-mermaid
    (+test-as-mermaid--render +test-as-mermaid--reply)
    (should (+test-mermaid--wait #'+test-as-mermaid--drawn-p))
    (let ((inhibit-read-only t)) (erase-buffer))
    (+test-as-mermaid--render +test-as-mermaid--reply)
    ;; Its drawing from the cache, once agent-shell's passes are done.
    (accept-process-output nil 0.05)
    (should (+test-as-mermaid--drawn-p))
    (should (= (length (+test-mermaid--runs mmdc)) 1))))

(ert-deftest agent-shell-mermaid/an-error-under-the-source ()
  (+test-as-mermaid
    (+test-as-mermaid--render "```mermaid\nflowchart TD\n    A --> ERROR\n```\n")
    (should (+test-mermaid--wait #'+test-as-mermaid--display))
    (let ((display (+test-as-mermaid--display)))
      (should (stringp display))
      (should (string-prefix-p "flowchart TD\n    A --> ERROR\nParse error on line 2:" display))
      (should (eq (get-text-property (string-search "Parse" display) 'face display) 'error)))
    ;; Nothing to open.
    (pcase-let ((`(,start . ,_) (+test-as-mermaid--region)))
      (should-not (get-text-property start 'keymap))
      (should-not (get-text-property start 'pointer)))))

(ert-deftest agent-shell-mermaid/a-diagram-opens-at-full-size ()
  "A drawn diagram opens as agent-shell's images do: RET or a click on it
visits its SVG, a hand pointer, a help-echo and a hint (the cursor on it) say
so. It's no taller than the window. Copied, still the Markdown."
  (+test-as-mermaid
    (+test-as-mermaid--render +test-as-mermaid--reply)
    (should (+test-mermaid--wait #'+test-as-mermaid--drawn-p))
    (pcase-let ((`(,start . ,_) (+test-as-mermaid--region)))
      (let ((file (image-property (+test-as-mermaid--display) :file))
            visited)
        (should (equal (get-text-property start 'help-echo) "Open image"))
        (should (eq (get-text-property start 'pointer) 'hand))
        ;; The cursor on it: the key and the file it opens, in the echo area.
        (let (hints)
          (cl-letf (((symbol-function 'agent-shell-markdown--echo-hint)
                     (lambda (text) (push text hints))))
            (dolist (sensor (get-text-property start 'cursor-sensor-functions))
              (funcall sensor (selected-window) (point-min) 'entered)))
          (should (= (length hints) 1))
          (should (string-prefix-p (concat "Press RET to open: " (abbreviate-file-name file))
                                   (substring-no-properties (car hints)))))
        (cl-letf (((symbol-function 'agent-shell-markdown-visit-file)
                   (lambda (&rest args) (push (plist-get args :file) visited))))
          (goto-char start)
          (call-interactively (key-binding (kbd "RET")))
          (call-interactively (lookup-key (get-text-property start 'keymap) [mouse-1])))
        (should (equal visited (list file file)))
        (should (= (image-property (+test-as-mermaid--display) :max-height) (window-body-height nil t)))
        (should (equal (agent-shell-markdown-reconstruct (point-min) (point-max)) +test-as-mermaid--reply))))))

(ert-deftest agent-shell-mermaid/without-mmdc-what-to-install ()
  (+test-as-mermaid
    (let ((+my/mermaid-mmdc (expand-file-name "no-such-mmdc" +test-tmp)))
      (+test-as-mermaid--render +test-as-mermaid--reply)
      (should (+test-mermaid--wait #'+test-as-mermaid--display))
      (should (string-search "npm install -g @mermaid-js/mermaid-cli" (+test-as-mermaid--display))))))

(ert-deftest agent-shell-mermaid/a-theme-switch-draws-again ()
  (+test-as-mermaid
    (+test-as-mermaid--render +test-as-mermaid--reply)
    (should (+test-mermaid--wait #'+test-as-mermaid--drawn-p))
    (let ((dark (image-property (+test-as-mermaid--display) :file)))
      (+test-mermaid--theme +test-mermaid--light
        (run-hooks '+my/mermaid-theme-hook)
        (should (+test-mermaid--wait
                 (lambda () (not (equal (image-property (+test-as-mermaid--display) :file) dark)))))
        (should (string-search "\"darkMode\":false"
                               (+test-mermaid--text (image-property (+test-as-mermaid--display) :file))))))))

(ert-deftest agent-shell-mermaid/resized-as-images-are ()
  (+test-as-mermaid
    (+test-as-mermaid--render +test-as-mermaid--reply)
    (should (+test-mermaid--wait #'+test-as-mermaid--drawn-p))
    (pcase-let ((`(,start . ,_) (+test-as-mermaid--region)))
      (should (eq (get-text-property start 'agent-shell-markdown-image-width-ratio) 'default))
      (let ((agent-shell-markdown-image-max-width 0.5))
        (agent-shell-markdown-rerender-images :force t)
        (should (= (image-property (get-text-property start 'display) :max-width)
                   (round (* 0.5 (window-body-width nil t)))))))))

(ert-deftest agent-shell-mermaid/a-terminal-or-no-mermaid-a-code-block ()
  (+test-as-mermaid
    (cl-letf (((symbol-function 'display-graphic-p) #'ignore))
      (+test-as-mermaid--render +test-as-mermaid--reply))
    (should-not (+test-as-mermaid--region))
    ;; agent-shell's own code block.
    (should (text-property-any (point-min) (point-max) 'agent-shell-markdown-source-block-body t)))
  (+test-as-mermaid
    (cl-letf (((symbol-function '+my/agent-shell-mermaid-p) #'ignore))
      (+test-as-mermaid--render +test-as-mermaid--reply))
    (should-not (+test-as-mermaid--region))))

(ert-deftest agent-shell-mermaid/claude-is-told ()
  (should (string-search "```mermaid" (+my/agent-shell-mermaid-context)))
  (should (string-search "instead of rendering diagram code to an image" (+my/agent-shell-mermaid-context)))
  (should (string-search "prefer top-down layouts" (+my/agent-shell-mermaid-context)))
  (cl-letf (((symbol-function 'fboundp)
             (let ((original (symbol-function 'fboundp)))
               (lambda (symbol) (and (not (eq symbol '+my/mermaid-render)) (funcall original symbol))))))
    (should-not (+my/agent-shell-mermaid-context))))

(ert-deftest agent-shell-mermaid/none-left-none-drawn ()
  "A diagram no buffer shows by the time it's drawn (its reply's buffer gone,
Agent UI's markdown drawing its own): mmdc isn't run."
  (+test-as-mermaid
    (+test-as-mermaid--render +test-as-mermaid--reply)
    (let ((inhibit-read-only t)) (erase-buffer))
    (accept-process-output nil 0.2)
    (should-not (+test-mermaid--runs mmdc))))
