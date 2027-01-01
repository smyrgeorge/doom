;;; $DOOMDIR/config/webkit/neomacs.el -*- lexical-binding: t; -*-
;; WebKit pages in neomacs: how their answers come back. Loaded from
;; config/webkit.el, in neomacs only (docs/neomacs.md).

;; ANSWERS
;; Neomacs sends no `javascript-callback' event: it calls the function given
;; to `xwidget-webkit-execute-script' itself, with the value alone, in
;; whatever buffer is current. So it's given one that hands the value on as
;; the event does (`+my/webkit--callback' in links.el). A closure is safe here:
;; neomacs keeps a pending one from its garbage collector.
(defun +my/webkit--direct-answer (xwidget callback)
  "The function neomacs calls with the value XWIDGET's page answers, for
CALLBACK (see above)."
  (lambda (value) (+my/webkit--answered xwidget callback value)))

(setq +my/webkit-answer-function #'+my/webkit--direct-answer)
