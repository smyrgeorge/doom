;;; $DOOMDIR/config/email/quotes.el -*- lexical-binding: t; -*-
;; A reply's quoted original, folded. Loaded from config/email.el.

(declare-function dom-tag "dom" (node))
(declare-function dom-attr "dom" (node attr))
(declare-function dom-children "dom" (node))
(declare-function dom-texts "dom" (node &optional separator))
(declare-function shr-generic "shr" (dom))
(declare-function notmuch-show-message-extent "notmuch-show" ())
(declare-function notmuch-match-content-type "notmuch-lib" (t1 t2))
(defvar shr-external-rendering-functions)

;; THE QUOTED ORIGINAL, FOLDED
;; A reply's HTML ends with the message it answers (its whole thread, often):
;; folded, as macOS's Mail does, a line in its place, "See more from NAME"
;; (who wrote it), RET or a click unfolding it ("See less" folds it again);
;; unfolded, a bar in the accent colour down its left. Where it starts, from
;; how each mail program marks it in the HTML, before shr draws it: Gmail's
;; gmail_quote, Outlook's appendonsend, divRplyFwdMsg and the line before its
;; From:, an <hr> before a From:, Outlook's bordered From: block, Apple Mail's
;; and Thunderbird's <blockquote type="cite">, Yahoo's yahoo_quoted; folded
;; from there to the part's end (a reply's own text comes first). Not folded:
;; a forward (its subject Fwd:, Fw:...: the original is what it's for), nor a
;; quote with no text of the reply's above it. Plain text: notmuch's own
;; folding of "> " lines.
(defconst +my/email--quote-from
  "\\`[[:space:]]*\\*?\\(?:From\\|De\\|Von\\|Da\\|Από\\|Van\\|Od\\)[[:space:]]*\\*?:"
  "A quoted message's From: line (some of the languages Outlook writes it in).")

(defconst +my/email--forward-subject
  "\\`[[:space:]]*\\(?:\\[[^]]*\\][[:space:]]*\\)?\\(?:fwd?\\|fw\\|tr\\|wg\\|rv\\|enc\\|πρθ\\|προώθ[^:]*\\)[[:space:]]*:"
  "A forward's subject: its original not folded.")

(defvar +my/email--quote-marker nil
  "Where the quoted message starts in the part being drawn, or nil.")

(defvar +my/email--quoting nil
  "Non-nil while a message's HTML part is drawn: its quote marked.")

(defun +my/email--quote-start-p (node next)
  "Non-nil if NODE (NEXT the element after it) starts a quoted message."
  (let ((tag (dom-tag node))
        (class (or (dom-attr node 'class) ""))
        (id (or (dom-attr node 'id) "")))
    (or (string-match-p "\\bgmail_quote\\b" class)
        (string-match-p "\\byahoo_quoted\\b" class)
        (member id '("appendonsend" "divRplyFwdMsg"))
        (and (eq tag 'blockquote) (equal (dom-attr node 'type) "cite"))
        (and (eq tag 'hr) next (consp next)
             (or (equal (dom-attr next 'id) "divRplyFwdMsg")
                 (string-match-p +my/email--quote-from (dom-texts next ""))))
        (and (eq tag 'div)
             (string-match-p "border-top: *solid" (or (dom-attr node 'style) ""))
             (string-match-p +my/email--quote-from (dom-texts node ""))))))

(defun +my/email--quote-node (dom)
  "The first node of DOM starting a quoted message (see above), or nil."
  (let ((children (dom-children dom))
        found)
    (while (and children (not found))
      (let ((node (car children)))
        (when (and (consp node) (symbolp (car node)))
          (setq found (if (+my/email--quote-start-p node (seq-find #'consp (cdr children)))
                          node
                        (+my/email--quote-node node)))))
      (setq children (cdr children)))
    found))

(defun +my/email--mark-quote (dom)
  "DOM with its quoted message's first node wrapped, for shr to mark where
it starts (`+my/email--shr-quote'). DOM, changed in place."
  (when-let* ((node (+my/email--quote-node dom)))
    (let ((original (cons (car node) (cdr node))))
      (setcar node '+my-email-quote)
      (setcdr node (list nil original))))
  dom)

(defun +my/email--shr-quote (dom)
  "shr drawing the quoted message's first node: as it is, where it starts
noted."
  (unless +my/email--quote-marker
    (setq +my/email--quote-marker (copy-marker (point))))
  (shr-generic dom))

(defun +my/email--shr-document-a (args)
  "`shr-insert-document''s ARGS, a message's quote marked (see above)."
  (if +my/email--quoting
      (cons (+my/email--mark-quote (car args)) (cdr args))
    args))

(advice-add 'shr-insert-document :filter-args #'+my/email--shr-document-a)

(defun +my/email--quote-name (start end)
  "Who wrote the quoted message from START to END: its From:'s name, or
\"NAME <ADDRESS> wrote:\" (Gmail's, Apple Mail's, in any language); nil if
neither's there."
  (let ((case-fold-search nil)
        (text (buffer-substring-no-properties start (min end (+ start 800)))))
    (cond ((string-match "^[[:space:]]*\\*?\\(?:From\\|De\\|Von\\|Da\\|Από\\|Van\\|Od\\)[[:space:]]*\\*?:\\*?[[:space:]]*\\([^<\n[]+?\\)[[:space:]]*\\(?:<\\|\\[\\|\n\\|$\\)" text)
           (string-trim (match-string 1 text) "[\"* ]+" "[\"* ]+"))
          ;; NAME <ADDRESS> wrote: (escribió:, schrieb:, a écrit :...).
          ((string-match "\\(\\(?:[[:upper:]][^ ,<\n]*[ ]+\\)*[[:upper:]][^ ,<\n]*\\)[ ]*\n?[ ]*<[^>\n]+>[[:space:]]*\\(?:[^[:space:]:<>]+[ ]?\\)\\{1,2\\}:" text)
           (replace-regexp-in-string "\\`\\(?:[AP]M\\|[ap]\\.m\\.\\)[ ]+" "" (match-string 1 text))))))

(defvar +my/email-quote-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'+my/email-toggle-quote)
    (define-key map [return] #'+my/email-toggle-quote)
    (define-key map [down-mouse-1] #'ignore)
    (define-key map [mouse-1] #'+my/email-toggle-quote)
    map)
  "Keys on a folded quote's line: RET or a click unfolds it, or folds it.")

(defconst +my/email--quote-rule "\\`[[:space:]]*\\(?:[-─━_=]\\{3,\\}[[:space:]]*\\)?\\'"
  "A line at a quote's start that's blank, or a rule (shr's <hr>).")

(defun +my/email--fold-quote (part-start part-end)
  "The quote marked in the part from PART-START to PART-END folded behind a
See more from NAME line (see above); the blank lines and rule it starts with
hidden, folded or not (the line marks its start)."
  (when-let* ((marker +my/email--quote-marker)
              (start (save-excursion (goto-char marker) (line-beginning-position)))
              ((< part-start start part-end))
              ;; Text of the reply's own above it.
              ((string-match-p "[[:alnum:]]" (buffer-substring-no-properties part-start start))))
    (let* ((name (+my/email--quote-name start part-end))
           (segment (lambda (text kind)
                      (propertize text '+my/email-quote-label kind)))
           (link (lambda (text kind)
                   (propertize text 'face '+my/email-quote-button '+my/email-quote-label kind
                               'mouse-face '+my/email-hover 'pointer 'hand
                               'help-echo "The quoted message, shown or folded")))
           (line (concat (funcall segment (+my/email--icon "nf-md-chevron_right" '+my/email-quote-button) 'more)
                         (funcall segment (propertize (+my/email--icon "nf-md-chevron_down" '+my/email-quote-button)
                                                      'invisible t)
                                  'less)
                         " "
                         (funcall link (if name (format "See more from %s" name) "See the quoted message") 'more)
                         (propertize (funcall link "See less" 'less) 'invisible t)))
           ;; Not moved by the next part or message inserted there.
           (end (copy-marker part-end)))
      (save-excursion
        (goto-char start)
        (insert line "\n"))
      (let* ((rule-start (+ start (length line) 1))
             (quote-start (save-excursion
                            (goto-char rule-start)
                            (while (and (< (point) end)
                                        (string-match-p +my/email--quote-rule
                                                        (buffer-substring-no-properties
                                                         (point) (line-end-position))))
                              (forward-line 1))
                            (point)))
             (fold (list :line (copy-marker start) :newline (copy-marker (1- rule-start))
                         :rule (copy-marker rule-start) :start (copy-marker quote-start) :end end
                         :folded t)))
        (add-text-properties start rule-start (list '+my/email-quote fold 'keymap +my/email-quote-map))
        ;; Its bar from the rule on: the line the quote's first shows on starts
        ;; there, hidden.
        (put-text-property rule-start end '+my/email-quoted t)
        (+my/email--quote-show fold t)))))

(defun +my/email--quote-show (fold folded)
  "FOLD folded (FOLDED) or not: the quote hidden from its line's end on (no
line starting in it: a line takes its left margin, the bar, from where it
starts) up to its last line's end, which ends the line; its rule hidden
either way; See more from NAME or See less, its arrow too."
  (let ((inhibit-read-only t)
        (end (plist-get fold :end)))
    (with-silent-modifications
      (put-text-property (plist-get fold :newline) end 'invisible nil)
      (put-text-property (plist-get fold :rule) (plist-get fold :start) 'invisible t)
      (when folded
        (put-text-property (plist-get fold :newline)
                           (if (eq (char-before end) ?\n) (1- end) end)
                           'invisible t))
      (let ((pos (plist-get fold :line))
            (line-end (plist-get fold :newline)))
        (while (< pos line-end)
          (let ((next (next-single-property-change pos '+my/email-quote-label nil line-end))
                (kind (get-text-property pos '+my/email-quote-label)))
            (when kind
              (put-text-property pos next 'invisible (if folded (eq kind 'less) (eq kind 'more))))
            (setq pos next)))))
    (plist-put fold :folded folded)))

(defun +my/email--quote-extend (fold end)
  "FOLD running on to END (Apple Mail's quote, its original's attachment
splitting it in parts)."
  (let ((inhibit-read-only t)
        (from (marker-position (plist-get fold :end))))
    (when (< from end)
      (with-silent-modifications
        (put-text-property from end '+my/email-quoted t))
      (set-marker (plist-get fold :end) end)
      (+my/email--quote-show fold (plist-get fold :folded)))))

(defun +my/email--attachments-above (fold bottom)
  "The attachments after FOLD up to BOTTOM (its message's end: the reply's
own, after its HTML) moved above its See more line, their buttons with them
\(a part's found from its text's :notmuch-part, still there): under the
line they read as the quote's."
  (let ((inhibit-read-only t)
        (scan (marker-position (plist-get fold :end)))
        moves)
    (while (< scan bottom)
      (let ((next (next-single-property-change scan :notmuch-part nil bottom))
            (part (get-text-property scan :notmuch-part)))
        (when (and part (not (notmuch-match-content-type (plist-get part :content-type) "text/*")))
          (push (cons scan next) moves))
        (setq scan next)))
    (dolist (move (nreverse moves))
      (let* ((from (copy-marker (car move)))
             (to (copy-marker (cdr move)))
             (text (buffer-substring from to))
             (buttons (seq-filter (lambda (overlay) (overlay-get overlay 'button))
                                  (overlays-in from to)))
             (offsets (mapcar (lambda (overlay)
                                (list (- (overlay-start overlay) from) (- (overlay-end overlay) from)
                                      (overlay-properties overlay)))
                              buttons))
             (line (plist-get fold :line))
             (at (marker-position line)))
        (mapc #'delete-overlay buttons)
        (delete-region from to)
        (save-excursion
          (goto-char at)
          (insert text)
          (dolist (offset offsets)
            (let ((overlay (make-overlay (+ at (nth 0 offset)) (+ at (nth 1 offset)) nil t nil)))
              (cl-loop for (key value) on (nth 2 offset) by #'cddr
                       do (overlay-put overlay key value))
              ;; An overlay button's `button' is itself, not the one deleted.
              (overlay-put overlay 'button overlay)))
          ;; The See more line after them.
          (set-marker line (point)))))))

(defun +my/email--quotes-parts ()
  "A thread's folded quotes taking in the message's parts after them up to
its last HTML part: Apple Mail splits a reply's HTML around the quoted
original's attachments, the rest of the quote a part of its own. A reply's
own attachments, after its HTML, moved above its See more line."
  (save-excursion
    (let ((pos (point-min)))
      (while (setq pos (text-property-not-all pos (point-max) '+my/email-quote nil))
        (let* ((fold (get-text-property pos '+my/email-quote))
               (bottom (save-excursion (goto-char pos) (cdr (notmuch-show-message-extent))))
               (scan (marker-position (plist-get fold :end)))
               last-html)
          (while (< scan bottom)
            (let ((next (next-single-property-change scan :notmuch-part nil bottom))
                  (part (get-text-property scan :notmuch-part)))
              (when (equal (plist-get part :content-type) "text/html")
                (setq last-html next))
              (setq scan next)))
          (when last-html
            (+my/email--quote-extend fold last-html))
          (+my/email--attachments-above fold bottom)
          (setq pos (next-single-property-change (plist-get fold :line) '+my/email-quote nil (point-max))))))))

(add-hook 'notmuch-show-hook #'+my/email--quotes-parts)

(defun +my/email-toggle-quote (&optional event)
  "The quote at point (or clicked: EVENT) unfolded, or folded again (see
above)."
  (interactive (list last-nonmenu-event))
  (let* ((position (and (mouse-event-p event) (event-start event)))
         (window (and position (posn-window position))))
    (when (window-live-p window)
      (select-window window))
    (when-let* ((fold (get-text-property (or (and position (posn-point position)) (point))
                                         '+my/email-quote)))
      (+my/email--quote-show fold (not (plist-get fold :folded))))))

(defun +my/email--quotes-a (fn &rest args)
  "Around notmuch's text/html part: its quote folded (see above); not a
forward's."
  ;; Loaded first: its options bound below, not unbound once it's loaded.
  (require 'shr)
  (let* ((message (car args))
         (subject (or (plist-get (plist-get message :headers) :Subject) ""))
         (start (point))
         (+my/email--quote-marker nil)
         (+my/email--quoting (not (let ((case-fold-search t))
                                    (string-match-p +my/email--forward-subject subject))))
         (shr-external-rendering-functions
          (cons '(+my-email-quote . +my/email--shr-quote) shr-external-rendering-functions)))
    (prog1 (apply fn args)
      (when +my/email--quoting
        (+my/email--fold-quote start (point))))))

(advice-add 'notmuch-show-insert-part-text/html :around #'+my/email--quotes-a)
