;;; $DOOMDIR/config/treemacs/scope.el -*- lexical-binding: t; -*-
;; The sidebar of each workspace (persp-mode's: treemacs-persp's scope), its
;; own. Loaded from config/treemacs.el.

;; ITS OWN TREEMACS WORKSPACE, AT ONCE
;; treemacs-persp gives a workspace its treemacs workspace ("Perspective
;; NAME") 0.1 s after it's switched to (a timer). Asked for one before that, a
;; scope with none yet took treemacs's pick: the one holding the buffer's
;; file, else the first in the list, another workspace's ("Perspective
;; doom"). The sidebar opened then (the first project file shown in a new
;; workspace: config/treemacs/follow.el's auto-open, "exclusively") replaced
;; that one's projects: the other workspace's sidebar showed the new project,
;; drawn out of step with it once switched back. The nil workspace (child
;; frames, a new frame not in one yet: "No Perspective") shared it the same
;; way. Now a scope with none gets its own first: treemacs-persp's, by its
;; name, made if missing.
(defvar +my/treemacs--ensuring nil
  "Non-nil while a scope's treemacs workspace is being made (no recursion).")

(defadvice! +my/treemacs-own-workspace-a (fn &rest args)
  :around #'treemacs-current-workspace
  (when (and (not +my/treemacs--ensuring)
             (not (bound-and-true-p treemacs-override-workspace))
             (eq (bound-and-true-p treemacs--current-scope-type) 'treemacs-persp-scope)
             (fboundp 'treemacs-persp--ensure-workspace-exists)
             (not (treemacs-current-scope-shelf)))
    (let ((+my/treemacs--ensuring t))
      (treemacs-persp--ensure-workspace-exists)))
  (apply fn args))

;; NO TWO OF A NAME
;; A workspace renamed (Doom's "#1" named after its project) renamed its
;; treemacs workspace too, even to a name another one had (left from an
;; earlier session, its workspace closed): two "Perspective doom", the first
;; found by name, the other never. Now the one that had the name goes (no
;; workspace open has that name: it's the renamed one's now): the renamed
;; workspace's, shown, keeps its projects.
(defadvice! +my/treemacs-persp-rename-no-duplicate-a (fn perspective old-name new-name)
  :around #'treemacs-persp--on-perspective-rename
  (when-let* ((taken (treemacs--find-workspace-by-name (treemacs-persp--format-workspace-name new-name)))
              (old (treemacs--find-workspace-by-name (treemacs-persp--format-workspace-name old-name)))
              ((not (eq taken old))))
    (setq treemacs--workspaces (delq taken treemacs--workspaces)))
  (funcall fn perspective old-name new-name))

;; A TREE KILLED FORGETS ONLY ITSELF
;; A tree killed (`treemacs--on-buffer-kill', on its kill-buffer-hook) made
;; treemacs forget the CURRENT workspace's tree, not the killed one, and stop
;; the current tree's file watches, not the killed one's. Deleting a
;; workspace kills its tree once Doom has switched to another
;; (`+workspace/kill'): that one's tree was forgotten, though still there.
;; Opened again (a switch, follow.el's auto-open), treemacs made it anew in
;; the buffer of its name, the old one, and drew the project after the old
;; text: the root twice, the header "doom  main" twice (doom-djc.72). Now,
;; while the hook runs, the current workspace's shelf (its tree, its treemacs
;; workspace) is the killed tree's own, a throwaway one if no workspace holds
;; it: treemacs forgets that tree and stops its watches, the others kept.
(defvar treemacs--scope-storage)

(defun +my/treemacs--own-shelf ()
  "The shelf (a workspace's tree and treemacs workspace) whose tree is the
current buffer; nil if none."
  (cdr (seq-find (lambda (scope) (eq (treemacs-scope-shelf->buffer (cdr scope)) (current-buffer)))
                 (treemacs--scope-store))))

(defadvice! +my/treemacs-kill-forgets-own-tree-a (fn)
  :around #'treemacs--on-buffer-kill
  (let ((treemacs--scope-storage
         (cons (cons (treemacs-current-scope)
                     (or (+my/treemacs--own-shelf)
                         (treemacs-scope-shelf->create! :buffer (current-buffer))))
               treemacs--scope-storage)))
    (funcall fn)))

;; A NEW TREE STARTS EMPTY
;; Treemacs makes a workspace's tree in the buffer of its name, an old one if
;; it's still there: `treemacs-mode' resets its state, not its text, and the
;; projects are drawn at point, among the old lines. A tree forgotten though
;; still there (as above, or by a cause not seen yet) came back with its root
;; twice. Now a tree made anew starts from an empty buffer, its overlays gone
;; (the sticky title's hidden line: config/treemacs/sticky.el).
(defadvice! +my/treemacs-new-tree-empty-a (buffer)
  :filter-return #'treemacs--create-buffer-for-scope
  (with-current-buffer buffer
    (let ((inhibit-read-only t))
      (widen)
      (erase-buffer)
      (delete-all-overlays)))
  buffer)
