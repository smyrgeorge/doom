;;; tests/unit/test-menu-bar.el -*- lexical-binding: t; -*-
;; config/emacs/menu-bar.el: the menus of `+my/menu-bar-hidden' (Perspectives,
;; Projectile, YASnippet, Outline, comint's Complete) left out of the menu
;; bar, the others kept, as a terminal Emacs on a pty draws its menu bar (made
;; as macOS's is); the modes' keymaps and keys as they were.

(+test-load "config/emacs")

;; After the part: shell.el copies comint's Complete as it loads.
(require 'persp-mode)
(require 'projectile)
(require 'yasnippet)
(require 'outline)
(require 'shell)

(defconst +test-menu-bar--hidden '("Perspectives" "Projectile" "YASnippet" "Outline")
  "The menus left out in a buffer with their modes on, as the menu bar names
them.")

(defconst +test-menu-bar--kept '("File" "Edit" "Options" "Buffers" "Tools" "Help")
  "The menus every buffer keeps.")

;; ====== THE LIST ======

(ert-deftest menu-bar/these-five ()
  (should (equal +my/menu-bar-hidden '(perspectives projectile yasnippet outline completion))))

(ert-deftest menu-bar/only-their-menu-keys-bound ()
  "Each one's [menu-bar KEY] bound to `undefined', nothing else: the modes'
keys are left alone."
  (let ((map (cdar +my/menu-bar--alist))
        prefixes menus)
    (map-keymap (lambda (key _) (push key prefixes)) map)
    (should (equal prefixes '(menu-bar)))
    (map-keymap (lambda (key binding)
                  (should (eq binding 'undefined))
                  (push key menus))
                (lookup-key map [menu-bar]))
    (should (equal (sort menus #'string<)
                   (sort (copy-sequence +my/menu-bar-hidden) #'string<)))))

(ert-deftest menu-bar/above-the-modes-maps ()
  "An emulation map, always on: above every minor mode's and the buffer's."
  (should (memq '+my/menu-bar--alist emulation-mode-map-alists))
  (should (eq (caar +my/menu-bar--alist) t)))

(ert-deftest menu-bar/the-list-changed ()
  "`+my/menu-bar-hide' again: the list as it is now."
  (unwind-protect
      (let ((+my/menu-bar-hidden '(projectile)))
        (+my/menu-bar-hide)
        (should (eq (lookup-key (cdar +my/menu-bar--alist) [menu-bar projectile]) 'undefined))
        (should-not (lookup-key (cdar +my/menu-bar--alist) [menu-bar outline]))
        (should (= (seq-count (lambda (a) (eq a '+my/menu-bar--alist)) emulation-mode-map-alists) 1)))
    (+my/menu-bar-hide)))

;; ====== THE MODES ======

(ert-deftest menu-bar/modes-keymaps-untouched ()
  "Each mode's keymap keeps its menu (shell.el, loaded after, copied comint's
Complete: no error)."
  (dolist (menu '((projectile-mode-map projectile)
                  (yas-minor-mode-map yasnippet)
                  (outline-minor-mode-map outline)
                  (comint-mode-map completion)
                  (comint-mode-map inout)
                  (shell-mode-map completion)))
    (should (keymapp (lookup-key (symbol-value (car menu)) (vector 'menu-bar (cadr menu)))))))

(ert-deftest menu-bar/modes-keys-as-before ()
  (with-temp-buffer
    (yas-minor-mode 1)
    (outline-minor-mode 1)
    (should (eq (key-binding (kbd "C-c & C-s")) #'yas-insert-snippet))
    (should (eq (key-binding (kbd "C-c @ C-a")) #'outline-show-all))
    (should (eq (key-binding [menu-bar yasnippet]) 'undefined))
    (should (eq (key-binding [menu-bar outline]) 'undefined)))
  (with-temp-buffer
    (shell-mode)
    (should (eq (key-binding (kbd "C-c C-c")) #'comint-interrupt-subjob))
    (should (eq (key-binding (kbd "TAB")) #'completion-at-point))
    (should (eq (key-binding [menu-bar completion]) 'undefined))
    (should (keymapp (key-binding [menu-bar inout])))
    (should (keymapp (key-binding [menu-bar signals])))))

;; ====== THE MENU BAR, AS DRAWN ======

(defun +test-menu-bar--drawn ()
  "Run a terminal Emacs on a pty, its menu bar on, with persp-mode and
projectile-mode on: draw a buffer with yas-minor-mode and outline-minor-mode
on (\"modes\") and a shell-mode one (\"shell\"), then, this file loaded,
both again (\"modes-hidden\", \"shell-hidden\"). What it wrote for each: an
alist (PHASE . OUTPUT)."
  (let* ((home (make-temp-file (+test-tmp-file "menu-bar-home-") t))
         (setup
          (format "%S"
                  `(progn
                     (run-at-time 40 nil #'kill-emacs 3)
                     (setq +my/menu-bar-hidden ',+my/menu-bar-hidden)
                     (require 'persp-mode)
                     (require 'projectile)
                     (require 'yasnippet)
                     (require 'shell)
                     (persp-mode 1)
                     (projectile-mode 1)
                     (with-current-buffer (get-buffer-create "modes")
                       (yas-minor-mode 1)
                       (outline-minor-mode 1)
                       (setq mode-line-format nil))
                     (with-current-buffer (get-buffer-create "shell")
                       (shell-mode)
                       (setq mode-line-format nil))
                     (defun +test-menu-bar--draw (buffer phase)
                       (switch-to-buffer buffer)
                       (message nil)
                       (redraw-frame)
                       (redisplay t)
                       (send-string-to-terminal (format "\e]2;menu-bar:%s\a" phase)))
                     (run-at-time 0.2 nil
                                  (lambda ()
                                    (+test-menu-bar--draw "modes" "modes")
                                    (+test-menu-bar--draw "shell" "shell")
                                    (+test-load "config/emacs/menu-bar")
                                    (+test-menu-bar--draw "modes" "modes-hidden")
                                    (+test-menu-bar--draw "shell" "shell-hidden")
                                    (kill-emacs 0))))))
         ;; vt100: no xterm queries to answer.
         (process-environment (append (list "TERM=vt100"
                                            (concat "TEST_TMP=" (file-name-as-directory home)))
                                      process-environment))
         (output "")
         (process (make-process
                   :name "menu-bar-emacs" :connection-type 'pty :coding 'binary :noquery t
                   :command (list (expand-file-name invocation-name invocation-directory)
                                  "-nw" "-Q" (concat "--init-directory=" home)
                                  "-l" (expand-file-name "helper.el" +test-dir) "--eval" setup)
                   :filter (lambda (_ string) (setq output (concat output string)))
                   :sentinel #'+test-process-sentinel)))
    (set-process-window-size process 30 160)
    (with-timeout (60 (delete-process process) (error "The terminal Emacs didn't quit: %S" output))
      (while (not (+test-process-ended-p process))
        (accept-process-output process 0.1)))
    (should (eq (process-exit-status process) 0))
    (let ((start 0)
          phases)
      (dolist (phase '("modes" "shell" "modes-hidden" "shell-hidden"))
        (let ((end (string-search (format "\e]2;menu-bar:%s\a" phase) output start)))
          (should end)
          (push (cons phase (substring output start end)) phases)
          (setq start end)))
      (nreverse phases))))

(ert-deftest menu-bar/as-drawn ()
  "Before: the modes' menus shown (what's tested is drawn). After: not them;
In/Out, Signals and the rest kept."
  (let* ((drawn (+test-menu-bar--drawn))
         (shows (lambda (phase menu) (string-search menu (cdr (assoc phase drawn))))))
    (dolist (menu (append +test-menu-bar--hidden +test-menu-bar--kept))
      (should (funcall shows "modes" menu)))
    (dolist (menu '("Complete" "In/Out" "Signals"))
      (should (funcall shows "shell" menu)))
    (dolist (menu +test-menu-bar--hidden)
      (should-not (funcall shows "modes-hidden" menu)))
    (dolist (menu +test-menu-bar--kept)
      (should (funcall shows "modes-hidden" menu)))
    (should-not (funcall shows "shell-hidden" "Complete"))
    (dolist (menu (append '("In/Out" "Signals") +test-menu-bar--kept))
      (should (funcall shows "shell-hidden" menu)))))

;; ====== LOADED ======

(ert-deftest menu-bar/config-emacs-loads-it ()
  "config.el loads config/emacs.el, which loads this file."
  (dolist (check '(("config.el" load! "config/emacs")
                   ("config/emacs.el" load! "emacs/menu-bar")))
    (with-temp-buffer
      (insert-file-contents (expand-file-name (car check) +test-root))
      (let (forms)
        (condition-case nil
            (while t (push (read (current-buffer)) forms))
          (end-of-file))
        (should (member (cdr check) forms))))))
