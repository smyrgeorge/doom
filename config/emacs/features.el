;;; $DOOMDIR/config/emacs/features.el -*- lexical-binding: t; -*-
;; Whole features turned off, from .local/init.el (docs/local.md). Loaded from
;; config/emacs.el. config.el loads each feature that can be off with
;; `+my/feature!', which leaves it out when you named it in `+my/features-off';
;; the others' code asks `+my/feature-p' before using one. A name that can't
;; be off (a feature the others need, loaded with a plain `load!') or that's
;; no feature: a warning, once config.el has loaded them all
;; (`+my/features-check').

(defvar doom-user-dir)
(defvar +my/features-off)               ; config.el's (YOUR OWN)

(defvar +my/features-optional nil
  "The features that can be off: config/NAME's NAMEs config.el loads with
`+my/feature!', as it loaded.")

(defun +my/feature-p (name)
  "Non-nil unless you turned feature NAME off (`+my/features-off'): what
another feature does with it is done only then. NAME, one that can be off
\(config.el's `+my/feature!'s)."
  (not (memq name (ensure-list (bound-and-true-p +my/features-off)))))

(defmacro +my/feature! (name)
  "config/NAME loaded, as `load!' loads it, unless you turned NAME off
\(`+my/features-off'). NAME, a symbol: a feature that can be off."
  `(progn
     (cl-pushnew ',name +my/features-optional)
     (when (+my/feature-p ',name)
       (load! ,(concat "config/" (symbol-name name))))))

(defun +my/feature--file (name)
  "Feature NAME's file, config/NAME.el."
  (expand-file-name (format "config/%s.el" name) doom-user-dir))

(defun +my/features-check ()
  "Warn of the names in `+my/features-off' config.el didn't leave off: a
feature the others need (loaded all the same), or none. The features that
can be off said."
  (let* ((refused (seq-remove (lambda (name) (memq name +my/features-optional))
                              (ensure-list (bound-and-true-p +my/features-off))))
         (needed (seq-filter (lambda (name)
                               (and (symbolp name) (file-exists-p (+my/feature--file name))))
                             refused))
         (unknown (seq-difference refused needed))
         (names (lambda (list) (mapconcat (lambda (name) (format "%S" name)) list ", "))))
    (when refused
      (display-warning
       'features
       (concat "+my/features-off (.local/init.el): "
               (when needed
                 (format "%s can't be off, the other features need %s: loaded. "
                         (funcall names needed) (if (cdr needed) "them" "it")))
               (when unknown
                 (format "No feature %s. " (funcall names unknown)))
               (format "Those that can be off: %s."
                       (funcall names (sort (copy-sequence +my/features-optional) #'string<))))))))

(defun +my/feature-of (file)
  "The feature turned off FILE is of (config/NAME.el, or in config/NAME/),
or nil."
  (let ((name (file-relative-name file (expand-file-name "config/" doom-user-dir))))
    (seq-find (lambda (feature)
                (and (memq feature +my/features-optional)
                     (string-match-p (format "\\`%s\\(?:\\.el\\'\\|/\\)" (regexp-quote (symbol-name feature)))
                                     name)))
              (ensure-list (bound-and-true-p +my/features-off)))))

(defun +my/features-loaded-off ()
  "The features you turned off that this Emacs loaded all the same: turned
off since it started (config.el loaded again), off once it restarts."
  (seq-filter (lambda (name)
                (and (memq name +my/features-optional)
                     (assoc (+my/feature--file name) load-history)))
              (ensure-list (bound-and-true-p +my/features-off))))
