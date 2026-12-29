;;; tests/unit/test-agent-workspace-remote.el -*- lexical-binding: t; -*-
;; packages.el's agent-workspace-remote and config/agent-workspace-remote.el:
;; the package declared once its main file is in ~/dev/agent-workspace-remote
;; (HOME a folder of the test's), not before (no folder, an empty one); loaded
;; once it's installed, nothing said while it isn't. cmd/agent-workspace-remote:
;; the installed package's command, 127 while there's none.

(require 'cl-lib)

(defun +test-remote--declared (home)
  "What packages.el declares of agent-workspace-remote with HOME: its
`package!' plist, or nil. Nothing installed."
  (let ((process-environment (cons (concat "HOME=" home) process-environment))
        declared)
    (cl-letf (((symbol-function 'package!)
               (cons 'macro (lambda (name &rest plist)
                              `(push '(,name ,@plist) ,'+test-remote--packages)))))
      (defvar +test-remote--packages)
      (setq +test-remote--packages nil)
      (load (expand-file-name "packages.el" +test-root) nil t t)
      (setq declared +test-remote--packages))
    ;; The others are.
    (should (assq 'agent-workspace declared))
    (cdr (assq 'agent-workspace-remote declared))))

(ert-deftest agent-workspace-remote/declared-once-its-file-is-there ()
  (let* ((home (make-temp-file (+test-tmp-file "remote-home-") t))
         (dir (expand-file-name "dev/agent-workspace-remote/" home)))
    (should-not (+test-remote--declared home))
    (make-directory (expand-file-name ".git" dir) t)
    (should-not (+test-remote--declared home))
    (with-temp-file (expand-file-name "agent-workspace-remote.el" dir)
      (insert "(provide 'agent-workspace-remote)\n"))
    (should (equal (+test-remote--declared home)
                   '(:recipe (:local-repo "~/dev/agent-workspace-remote" :files (:defaults "bin")))))))

(ert-deftest agent-workspace-remote/loaded-once-installed ()
  "Its file in no `load-path': nothing loaded, no warning. A stand-in there:
loaded. config.el loads this config's file, as a feature that can be off."
  (let* ((dir (make-temp-file (+test-tmp-file "remote-package-") t))
         (load-path (cl-remove-if (lambda (path) (string-search "agent-workspace-remote" path)) load-path))
         (features (remq 'agent-workspace-remote features))
         warnings)
    (cl-letf (((symbol-function 'display-warning) (lambda (&rest args) (push args warnings))))
      (+test-load "config/agent-workspace-remote")
      (should-not (featurep 'agent-workspace-remote))
      (with-temp-file (expand-file-name "agent-workspace-remote.el" dir)
        (insert ";;; -*- lexical-binding: t; -*-\n(provide 'agent-workspace-remote)\n"))
      (push dir load-path)
      (+test-load "config/agent-workspace-remote")
      (should (featurep 'agent-workspace-remote)))
    (should-not warnings))
  (with-temp-buffer
    (insert-file-contents (expand-file-name "config.el" +test-root))
    (should (search-forward "\n(+my/feature! agent-workspace-remote)\n" nil t))))

(ert-deftest agent-workspace-remote/its-command ()
  "The package's command as Doom built it, its arguments and status passed on;
not installed: 127, said, not the package's own 125."
  (let* ((doom (make-temp-file (+test-tmp-file "remote-doom-") t))
         (process-environment (cons (concat "DOOM_EMACS_DIR=" doom) process-environment))
         (run (lambda ()
                (with-temp-buffer
                  (let ((status (call-process (expand-file-name "cmd/agent-workspace-remote" +test-root)
                                              nil t nil "run" "--on" "a label")))
                    (cons status (buffer-string))))))
         (command (expand-file-name
                   ".local/straight/build-1/agent-workspace-remote/bin/agent-workspace-remote" doom)))
    (let ((none (funcall run)))
      (should (eql (car none) 127))
      (should (string-search "isn't installed" (cdr none))))
    (make-directory (file-name-directory command) t)
    (with-temp-file command (insert "#!/bin/sh\nprintf '%s|' \"$@\"\nexit 125\n"))
    (set-file-modes command #o755)
    (should (equal (funcall run) '(125 . "run|--on|a label|")))))
