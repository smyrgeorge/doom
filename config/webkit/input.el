;;; $DOOMDIR/config/webkit/input.el -*- lexical-binding: t; -*-
;; The pointer, clicks, scrolling and copying. Loaded from config/webkit.el.

;; POINTER
;; Emacs draws its own mouse pointer over a view, the text I-beam everywhere,
;; so a page's CSS cursors never show (WebKit's hand over a link). The one
;; wanted goes into the `pointer' text property under the views, which Emacs's
;; pointer follows after the redisplay that brings. Which one:
;; - a page that says it (in its title, see WATCHING in js.el) gets it from its
;;   watch function with `+my/webkit-pointer'. Its mode sets
;;   `+my/webkit-own-pointer', so that it has no other before it says one;
;; - any other page: a hand over a link, a button or what its CSS gives a hand,
;;   else an arrow. The page is asked what's under the mouse (its title is left
;;   to it), as the mouse moves over it and once more after it stopped (WebKit
;;   may not have seen the last move yet): not while it rests, as each answer
;;   is an event to Emacs. One question at a time; one not answered in a second
;;   (WebKit never answers some, see JAVASCRIPT in js.el) is given up.

(defvar-local +my/webkit--pointer nil
  "The pointer shape the buffer's text has (see POINTER).")

(defun +my/webkit--set-pointer (shape)
  "The mouse pointer SHAPE over the buffer's views."
  (unless (eq shape +my/webkit--pointer)
    (setq +my/webkit--pointer shape)
    (with-silent-modifications
      (put-text-property (point-min) (point-max) 'pointer shape))))

(defun +my/webkit-pointer (window shape)
  "The mouse pointer SHAPE (`hand', `text', `arrow') over WINDOW's view, if
the mouse is over it: the page's own, from now on (see above)."
  (setq +my/webkit-own-pointer t)
  (when (eq window +my/webkit--under)
    (+my/webkit--set-pointer shape)))

(defconst +my/webkit--pointer-js
  "(function () {
  var hands = ':any-link, button:enabled, summary, select:enabled, [role=button], [role=link], ' +
    'input:is([type=button], [type=submit], [type=reset], [type=image], [type=file], ' +
    '[type=checkbox], [type=radio]):enabled';
  function under(parent) {
    for (var child = parent && parent.firstElementChild; child; child = child.nextElementSibling)
      if (child.matches(':hover')) return child;
    return null;
  }
  try {
    var element = document.documentElement, deepest = null;
    while (element) {
      if (element.matches(hands)) return 'hand';
      deepest = element;
      element = under(element) || under(element.shadowRoot);
    }
    return getComputedStyle(deepest).cursor === 'pointer' ? 'hand' : 'arrow';
  } catch (error) { return 'arrow'; }
})()"
  "JavaScript whose value is the pointer for what's under the mouse in a page
that says none (see above): hand or arrow.")

(defun +my/webkit--pointer-answer (shape)
  "The page answered SHAPE, its pointer (`+my/webkit--pointer-js')."
  (xwidget-put +my/webkit-answering '+my/webkit-pointer-asked nil)
  (unless +my/webkit-own-pointer
    (+my/webkit--set-pointer (if (equal shape "hand") 'hand 'arrow))))

(defun +my/webkit--default-pointer (window xwidget mouse)
  "Ask XWIDGET's page, WINDOW's, which pointer fits what's under the mouse, at
MOUSE (`mouse-pixel-position'), unless it says its own (see above)."
  (when (and (eq window +my/webkit--under)
             (not +my/webkit-own-pointer)
             (xwidget-get xwidget '+my/webkit-loaded)
             (let ((asked (xwidget-get xwidget '+my/webkit-pointer-asked)))
               (or (not asked) (> (- (float-time) asked) 1))))
    ;; (MOUSE . TIMES): where the mouse was, the times asked there.
    (let* ((last (xwidget-get xwidget '+my/webkit-pointer-at))
           (times (if (equal (car last) mouse) (cdr last) 0)))
      (when (< times 2)
        (xwidget-put xwidget '+my/webkit-pointer-at (cons mouse (1+ times)))
        (xwidget-put xwidget '+my/webkit-pointer-asked (float-time))
        (+my/webkit-ask +my/webkit--pointer-js #'+my/webkit--pointer-answer xwidget)))))

;; CLICKS
(defun +my/webkit-mouse-select (event)
  "A click on a page: select its window (the click itself is WebKit's)."
  (interactive "e")
  (let ((window (posn-window (event-start event))))
    (when (window-live-p window)
      (select-window window))))

(defun +my/webkit-bind-clicks (map)
  "In MAP, clicks are WebKit's (selecting text, links): Emacs only selects the
window, instead of starting a selection of its own (Evil's visual state, where
the page's keys don't apply)."
  (let ((keys '(([down-mouse-1] . +my/webkit-mouse-select)
                ([mouse-1] . ignore)
                ([drag-mouse-1] . ignore)
                ([double-down-mouse-1] . ignore)
                ([double-mouse-1] . ignore)
                ([triple-down-mouse-1] . ignore)
                ([triple-mouse-1] . ignore))))
    (pcase-dolist (`(,key . ,command) keys)
      (define-key map key command))
    (with-eval-after-load 'evil
      (pcase-dolist (`(,key . ,command) keys)
        (evil-define-key* '(normal motion visual) map key command)))))

;; COMMANDS
;; For pages with no keys of their own (a mode binds them): j / k, C-d / C-u,
;; C-f / C-b, gg / G scroll the selected window's view, h / l sideways (a page
;; wider than its pane); y / Cmd+C copy its selected text
;; (`+my/webkit-selection-script').
(defun +my/webkit-scroll-down (&optional count)
  "j: scroll the page down."
  (interactive "p")
  (+my/webkit-execute (format "window.scrollBy(0, %d)" (* (or count 1) +my/webkit-scroll-step))))

(defun +my/webkit-scroll-up (&optional count)
  "k: scroll the page up."
  (interactive "p")
  (+my/webkit-execute (format "window.scrollBy(0, %d)" (- (* (or count 1) +my/webkit-scroll-step)))))

(defun +my/webkit-scroll-left (&optional count)
  "h: scroll the page left."
  (interactive "p")
  (+my/webkit-execute (format "window.scrollBy(%d, 0)" (- (* (or count 1) +my/webkit-scroll-step)))))

(defun +my/webkit-scroll-right (&optional count)
  "l: scroll the page right."
  (interactive "p")
  (+my/webkit-execute (format "window.scrollBy(%d, 0)" (* (or count 1) +my/webkit-scroll-step))))

(defun +my/webkit-half-screen-down ()
  "C-d: half a screen down."
  (interactive)
  (+my/webkit-execute "window.scrollBy(0, innerHeight / 2)"))

(defun +my/webkit-half-screen-up ()
  "C-u: half a screen up."
  (interactive)
  (+my/webkit-execute "window.scrollBy(0, -innerHeight / 2)"))

(defun +my/webkit-screen-down ()
  "C-f: a screen down."
  (interactive)
  (+my/webkit-execute "window.scrollBy(0, innerHeight * 0.9)"))

(defun +my/webkit-screen-up ()
  "C-b: a screen up."
  (interactive)
  (+my/webkit-execute "window.scrollBy(0, -innerHeight * 0.9)"))

(defun +my/webkit-top ()
  "gg: the page's top."
  (interactive)
  (+my/webkit-execute "window.scrollTo(0, 0)"))

(defun +my/webkit-bottom ()
  "G: the page's bottom."
  (interactive)
  (+my/webkit-execute "window.scrollTo(0, document.documentElement.scrollHeight)"))

(defun +my/webkit-copied (text)
  "Put TEXT, a page's selection, in the kill ring (and the clipboard)."
  (if (and (stringp text) (not (string-blank-p text)))
      (progn (kill-new text)
             (message "Copied %d characters" (length text)))
    (message "No text selected")))

(defun +my/webkit-copy ()
  "y / Cmd+C: copy the text selected in the page (an answer awaited, see
JAVASCRIPT)."
  (interactive)
  (+my/webkit-ask +my/webkit-selection-script #'+my/webkit-copied))
