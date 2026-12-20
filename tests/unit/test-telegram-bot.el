;;; tests/unit/test-telegram-bot.el -*- lexical-binding: t; -*-
;; config/telegram/bot.el and bot-http.el, on the stand-in Telegram
;; (tests/helper-telegram.el, its Bot API and keyring): setting the bot up
;; (its token checked and kept, the pairing's code), only you heard, long
;; polling (again at once, after a while when Telegram is out of reach,
;; stopped on a refused token), sending (HTML, long text cut, a file,
;; buttons and their presses (a popup), a reply traced to what it's about, an edit,
;; answered elsewhere), the rate, forgetting it. curl: its configuration
;; on its stdin, the token on no command line.

(+test-load "config/emacs" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar +my/telegram-bot-retries)
(defvar +my/telegram-bot-rate)
(defvar +my/telegram-bot-rate-window)
(defvar +my/telegram-bot--code)
(defvar +my/telegram-bot-qrencode-program)
(defvar +my/telegram-bot-token-get-function)
(defvar +my/telegram-bot-token-save-function)
(defvar +my/telegram-bot-token-delete-function)
(defvar +my/telegram-bot-token-read-function)
(defvar auth-sources)
(defvar auth-source-save-behavior)
(defvar auth-source-netrc-use-gpg-tokens)

(defun +test-telegram-bot--sent-texts ()
  "The texts the bot sent, the oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (+test-telegram-bot-calls-of "sendMessage")))

(defun +test-telegram-bot--wait-sent (n)
  "Wait until the bot sent N messages."
  (+test-telegram-wait (lambda () (>= (length (+test-telegram-bot-calls-of "sendMessage")) n))
                       (format "%d messages sent" n)))

;; ====== SETTING IT UP ======

(ert-deftest telegram-bot/set-up-and-paired ()
  "The token checked (getMe), kept in the keyring under the bot's name; a
code shown; polling; a wrong code nothing; the right one from you: paired,
said, kept in its file (no secret), the window with its QR code closed."
  (+test-telegram-with
    (let ((code (+test-telegram-bot-setup-code)))
      (should (equal (+test-telegram--keyring-get :host "api.telegram.org" :user "stand_in_emacs_bot")
                     +test-telegram-bot-token))
      (+test-telegram-wait #'+test-telegram-bot-polling-p "polling")
      (should-not (+my/telegram-bot-paired-p))
      (let ((inhibit-message t))
        (+test-telegram-bot-message "/start 000000")
        (+test-telegram-bot-handled))
      (should-not (+my/telegram-bot-paired-p))
      (let ((window (display-buffer "*Telegram bot*" '(display-buffer-pop-up-window))))
        (should (window-live-p window))
        (+test-telegram-bot-message (concat "/start " code))
        (+test-telegram-wait #'+my/telegram-bot-paired-p "paired")
        (should-not (window-live-p window)))
      (should-not (get-buffer "*Telegram bot*"))
      (should (equal (plist-get (+my/telegram-bot-pairing) :user-id) 4242))
      (+test-telegram-bot--wait-sent 1)
      (should (string-prefix-p "Paired" (car (+test-telegram-bot--sent-texts))))
      (let ((file (with-temp-buffer (insert-file-contents +my/telegram-bot-file) (buffer-string))))
        (should (string-search ":user-id 4242" file))
        (should-not (string-search +test-telegram-bot-token file))))))

(ert-deftest telegram-bot/a-token-refused-or-malformed ()
  (+test-telegram-with
    (should-error (+my/telegram-bot-setup "not a token") :type 'user-error)
    (push '("getMe" . (:ok nil :error_code 401 :description "Unauthorized")) +test-telegram-bot-replies)
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (push (apply #'format format args) said))))
        (+my/telegram-bot-setup +test-telegram-bot-token)
        (+test-telegram-wait (lambda () said) "said"))
      (should (string-search "refused" (car said))))
    (should-not +test-telegram-keyring)))

(ert-deftest telegram-bot/pairing-by-a-link ()
  "The pairing's code: 32 of a link's characters, the system's random, a new
one each time; shown as the bot's link (a button opening it) and as the
/start line; no QR code without qrencode."
  (+test-telegram-with
    (let ((code (+test-telegram-bot-setup-code))
          (link nil))
      (should (string-match-p "\\`[A-Za-z0-9_-]\\{32\\}\\'" code))
      (with-current-buffer "*Telegram bot*"
        (should (string-search (concat "/start " code) (buffer-string)))
        (should-not (string-search "scan this" (buffer-string)))
        (goto-char (point-min))
        (search-forward "https://t.me/")
        (let ((button (button-at (point))))
          (should button)
          (cl-letf (((symbol-function 'browse-url) (lambda (url &rest _) (setq link url))))
            (button-activate button))))
      (should (equal link (concat "https://t.me/stand_in_emacs_bot?start=" code)))
      (+my/telegram-bot-stop)
      (should-not (equal code (+test-telegram-bot-setup-code))))))

(ert-deftest telegram-bot/pairing-qr-code ()
  "With qrencode: the link drawn as a QR code (text in a batch Emacs), the
link on qrencode's stdin, never on its command line."
  (+test-telegram-with
    (let ((qrencode (+test-tmp-file "telegram/qrencode")))
      (with-temp-file qrencode
        (insert "#!/bin/sh\nprintf 'ARGS[%s] ' \"$*\"; printf 'IN<'; cat; printf '>\\n'\n"))
      (set-file-modes qrencode #o755)
      (let* ((+my/telegram-bot-qrencode-program qrencode)
             (code (+test-telegram-bot-setup-code))
             (text (with-current-buffer "*Telegram bot*" (buffer-string))))
        (should (string-search "scan this" text))
        (should (string-search (format "IN<https://t.me/stand_in_emacs_bot?start=%s>" code) text))
        (should (string-match "ARGS\\[\\([^]]*\\)\\]" text))
        (should-not (string-search code (match-string 1 text)))))))

(ert-deftest telegram-bot/wrong-pairing-codes-counted ()
  "Wrong codes, from anyone, counted and said with who sent them; a bare
/start not counted; at the fifth, the code dropped, said: the right one
then pairs no one."
  (+test-telegram-with
    (let ((code (+test-telegram-bot-setup-code))
          said warned)
      (+test-telegram-wait #'+test-telegram-bot-polling-p "polling")
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (push (apply #'format format args) said)))
                ((symbol-function 'display-warning)
                 (lambda (_type text &rest _) (push text warned))))
        (dotimes (i 4)
          (+test-telegram-bot-message (format "/start wrong%d" i) :from +test-telegram-stranger)
          (+test-telegram-bot-handled))
        (should (string-search "a wrong pairing code from stranger, id 6666 (4 of 5)" (car said)))
        (+test-telegram-bot-message "/start" :from +test-telegram-stranger)
        (+test-telegram-bot-handled)
        (should (= (length (plist-get +my/telegram-bot--code :wrong)) 4))
        (should-not warned)
        (+test-telegram-bot-message "/start wrong-again")
        (+test-telegram-bot-handled)
        (should-not +my/telegram-bot--code)
        (should (string-search "dropped after 5 wrong ones (from stranger, id 6666; me, id 4242)" (car warned)))
        (+test-telegram-bot-message (concat "/start " code))
        (+test-telegram-bot-handled))
      (should-not (+my/telegram-bot-paired-p)))))

(ert-deftest telegram-bot/pairing-code-expired ()
  "The right code after 10 minutes: not paired, said, the code dropped."
  (+test-telegram-with
    (let ((code (+test-telegram-bot-setup-code))
          said)
      (+test-telegram-wait #'+test-telegram-bot-polling-p "polling")
      (plist-put +my/telegram-bot--code :until (time-subtract nil 1))
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (push (apply #'format format args) said))))
        (+test-telegram-bot-message (concat "/start " code))
        (+test-telegram-bot-handled))
      (should-not (+my/telegram-bot-paired-p))
      (should-not +my/telegram-bot--code)
      (should (seq-some (lambda (line) (string-search "expired" line)) said)))))

(ert-deftest telegram-bot/only-you ()
  "Someone else writing: ignored, kept, never answered."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (cl-letf (((symbol-function 'message) #'ignore))
      (+test-telegram-bot-message "let me in" :from +test-telegram-stranger)
      (+test-telegram-bot-handled))
    (should-not (+test-telegram-bot-calls-of "sendMessage"))
    (should (equal (plist-get (car +my/telegram-bot-ignored) :text) "let me in"))))

(ert-deftest telegram-bot/its-own-messages-nothing ()
  "Its own messages coming back (with topics on, a topic made): nothing
done, nothing kept, nothing said."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (&rest args) (push args said))))
        (+test-telegram-bot-message nil :from +test-telegram-bot-me)
        (+test-telegram-bot-handled))
      (should-not said))
    (should-not (+test-telegram-bot-calls-of "sendMessage"))
    (should-not +my/telegram-bot-ignored)))

;; ====== RECEIVING ======

(ert-deftest telegram-bot/polls-again-at-once ()
  "Each answer, the next call at once, past the updates seen."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let ((update (+test-telegram-bot-message "/unknown")))
      (+test-telegram-bot--wait-sent 1)
      (+test-telegram-wait #'+test-telegram-bot-polling-p "polling again")
      (should (equal (plist-get (car (last (+test-telegram-bot-calls-of "getUpdates"))) :offset)
                     (1+ (plist-get update :update_id)))))))

(ert-deftest telegram-bot/out-of-reach-then-again ()
  "No answer (the network down): again after a while; a refused token
\(401): stopped, said, the token forgotten."
  (+test-telegram-with
    (let ((+my/telegram-bot-retries '(0.05)))
      (push '("getUpdates" . network-error) +test-telegram-bot-replies)
      (+test-telegram-bot-paired)
      (should (>= (length (+test-telegram-bot-calls-of "getUpdates")) 2)))
    (+my/telegram-bot-stop)
    (push '("getUpdates" . (:ok nil :error_code 401 :description "Unauthorized")) +test-telegram-bot-replies)
    (let (warned)
      (cl-letf (((symbol-function 'display-warning) (lambda (_type text &rest _) (push text warned))))
        (+my/telegram-bot-start)
        (+test-telegram-wait (lambda () warned) "the warning"))
      (should (string-search "+my/telegram-bot-setup" (car warned))))
    (should-not (+my/telegram-bot-polling-p))
    (should-not +my/telegram-bot--token)))

(ert-deftest telegram-bot/your-message-to-the-hook ()
  "Your message to +my/telegram-bot-message-functions, with what the
message it replies to is about; none takes it: how to answer, said."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let (got)
      (add-hook '+my/telegram-bot-message-functions
                (lambda (message about) (push (list (plist-get message :text) about) got) (equal about 'q1)))
      (unwind-protect
          (progn
            (+my/telegram-bot-send "What colour?" :about 'q1)
            (+test-telegram-bot--wait-sent 1)
            (let ((id (plist-get (+test-telegram-bot-last-sent) :message_id)))
              (+test-telegram-bot-message "blue" :reply-to id)
              (+test-telegram-wait (lambda () got) "the hook")
              (should (equal (car got) '("blue" q1)))
              (should (= (length (+test-telegram-bot-calls-of "sendMessage")) 1))
              (+test-telegram-bot-message "hello")
              (+test-telegram-bot--wait-sent 2)
              (should (equal (car got) '("hello" nil)))
              (should (string-search "Your agents are in their crews' groups" (car (last (+test-telegram-bot--sent-texts)))))))
        (setq +my/telegram-bot-message-functions nil)))))

(ert-deftest telegram-bot/what-a-reply-nobody-takes-is-told ()
  "Not a reply: where your agents are. A reply to a message from before
Emacs started: said. A reply to one taking no answer: said."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (+test-telegram-bot-message "hello")
    (+test-telegram-bot--wait-sent 1)
    (should (string-search "write to one in its topic there" (car (last (+test-telegram-bot--sent-texts)))))
    (+test-telegram-bot-message "and this?" :reply-to 999)
    (+test-telegram-bot--wait-sent 2)
    (should (string-search "before Emacs started" (car (last (+test-telegram-bot--sent-texts)))))
    (+my/telegram-bot-send "The tests pass")
    (+test-telegram-bot--wait-sent 3)
    (+test-telegram-bot-message "great" :reply-to (plist-get (+test-telegram-bot-last-sent) :message_id))
    (+test-telegram-bot--wait-sent 4)
    (should (string-search "takes no answer" (car (last (+test-telegram-bot--sent-texts)))))))

;; ====== SENDING ======

(ert-deftest telegram-bot/html ()
  (should (equal (+my/telegram-bot-html "a < b & c > d") "a &lt; b &amp; c &gt; d"))
  (should (equal (+my/telegram-bot-html "run `npm install` **now**") "run <code>npm install</code> <b>now</b>"))
  (should (equal (+my/telegram-bot-html "```elisp\n(message \"<hi>\")\n```") "<pre>(message \"&lt;hi&gt;\")</pre>"))
  (should (equal (+my/telegram-bot-html "Then:\n```\nmake\n```\nand **go**" "ada")
                 "<b>ada</b>\nThen:\n<pre>make</pre>\nand <b>go</b>")))

(ert-deftest telegram-bot/html-a-table ()
  "A table in aligned columns, a ─ line under its header, in <pre>: its
cells' inline markup plain, \\| a |, a missing cell empty, the text around
it as before."
  (should (equal (+my/telegram-bot-html
                  (concat "The **roles**:\n"
                          "| Role | Labels |\n"
                          "|------|--------|\n"
                          "| builder | `build` |\n"
                          "| reviewer | **review** |\n"
                          "| x \\| y |\n"
                          "Done.")
                  "ada")
                 (concat "<b>ada</b>\nThe <b>roles</b>:\n<pre>"
                         "Role      Labels\n"
                         "────────  ──────\n"
                         "builder   build\n"
                         "reviewer  review\n"
                         "x | y"
                         "</pre>\nDone.")))
  ;; Not a table: no rule under it, or not as many cells as its header.
  (should (equal (+my/telegram-bot-html "a | b\nc | d") "a | b\nc | d"))
  (should (equal (+my/telegram-bot-html "a | b\n|---|") "a | b\n|---|")))

(ert-deftest telegram-bot/html-a-table-right-aligned-escaped-after ()
  "A column the rule right-aligns (---:) right-aligned, :---: centred;
widths by the text as typed, escaped after."
  (should (equal (+my/telegram-bot-html
                  "| Test | Time | Runs |\n|:--|--:|:-:|\n| a<b | 1.2s | 1 |\n| c&d | 10s | 100 |")
                 (concat "<pre>"
                         "Test  Time  Runs\n"
                         "────  ────  ────\n"
                         "a&lt;b   1.2s   1\n"
                         "c&amp;d    10s  100"
                         "</pre>"))))

(ert-deftest telegram-bot/html-a-table-wide-characters ()
  "Wide characters and emoji line up: widths by `string-width'."
  (should (equal (+my/telegram-bot-html "| Country | Code |\n|---|---|\n| 日本 | ja |\n| 🙂 | ok |\n| Italy | it |")
                 (concat "<pre>"
                         "Country  Code\n"
                         "───────  ────\n"
                         "日本     ja\n"
                         "🙂       ok\n"
                         "Italy    it"
                         "</pre>"))))

(ert-deftest telegram-bot/html-headings ()
  "A heading's text in bold, its #s gone, its inline markup plain; a
#hashtag, or # in a line, as typed."
  (should (equal (+my/telegram-bot-html "## The **plan**\nFirst `x`, issue #12\n#hashtag\n### Done ###\n####### seven")
                 "<b>The plan</b>\nFirst <code>x</code>, issue #12\n#hashtag\n<b>Done</b>\n####### seven"))
  (should (equal (+my/telegram-bot-html "# A < B") "<b>A &lt; B</b>")))

(ert-deftest telegram-bot/html-code-blocks-untouched ()
  "In a code block nothing's converted: a table, a heading, `code` as
typed. After it, mid-line, no heading."
  (should (equal (+my/telegram-bot-html "```\n| a | b |\n|---|---|\n# not a heading\n`x`\n```")
                 "<pre>| a | b |\n|---|---|\n# not a heading\n`x`</pre>"))
  (should (equal (+my/telegram-bot-html "```(+ 1 2)``` # no\n# yes")
                 "<pre>(+ 1 2)</pre> # no\n<b>yes</b>")))

(ert-deftest telegram-bot/sends-to-you ()
  "To your chat, as HTML, no link preview; a long text in pieces."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (+my/telegram-bot-send "Tests **pass**")
    (+test-telegram-bot--wait-sent 1)
    (let ((params (car (+test-telegram-bot-calls-of "sendMessage"))))
      (should (equal (plist-get params :chat_id) 4242))
      (should (equal (plist-get params :parse_mode) "HTML"))
      (should (equal (plist-get params :text) "Tests <b>pass</b>")))
    (+my/telegram-bot-send (mapconcat (lambda (n) (format "line %d of a long log" n)) (number-sequence 1 500) "\n"))
    (+test-telegram-bot--wait-sent 4)
    (should (seq-every-p (lambda (text) (<= (length text) 4096)) (+test-telegram-bot--sent-texts)))))

(ert-deftest telegram-bot/a-table-across-two-messages ()
  "A table too long for one message: cut between two, each piece in <pre>,
its columns the same in both (as the whole table's), its rows whole."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let* ((table (string-join (append '("| Name | Value |" "|---|---:|" "| A much longer name than the others | 0 |")
                                       (mapcar (lambda (n) (format "| item %d | %d |" n n)) (number-sequence 1 150)))
                               "\n"))
           (whole (+my/telegram-bot-html table)))
      (should (> (length whole) 4500))
      (+my/telegram-bot-send table)
      (+test-telegram-bot--wait-sent 2)
      (let ((texts (+test-telegram-bot--sent-texts)))
        (should (= (length texts) 2))
        (should (seq-every-p (lambda (text) (string-match-p "\\`<pre>[^<]+</pre>\\'" text)) texts))
        (should (equal (car (last (split-string (substring (cadr texts) 5 -6) "\n")))
                       (format "%-34s  %5s" "item 150" "150")))
        (should (equal (mapconcat (lambda (text) (substring text 5 -6)) texts "\n")
                       (substring whole 5 -6)))))))

(ert-deftest telegram-bot/a-file-or-a-photo ()
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let ((log (+test-file "telegram/build.log" "error\n")))
      (+my/telegram-bot-send "The build's log" :file log)
      (+my/telegram-bot-send "What I see" :photo log)
      (+test-telegram-wait (lambda () (and (+test-telegram-bot-calls-of "sendDocument") (+test-telegram-bot-calls-of "sendPhoto")))
                           "both sent")
      (let ((document (car (+test-telegram-bot-calls-of "sendDocument"))))
        (should (equal (plist-get document :document) (list :file log)))
        (should (equal (plist-get document :caption) "The build's log"))))))

(ert-deftest telegram-bot/buttons-and-their-presses ()
  "Buttons under the last piece; a press: acknowledged, the callback gets
its value and what the message is about. A press on a message from before
Emacs started: said, its buttons gone."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let (pressed)
      (+my/telegram-bot-send "Run npm install?" :about 'perm
                             :buttons '((("Allow" . allow) ("Reject" . reject)))
                             :callback (lambda (value about) (push (list value about) pressed)))
      (+test-telegram-bot--wait-sent 1)
      (let* ((sent (+test-telegram-bot-last-sent))
             (row (car (plist-get (plist-get sent :reply_markup) :inline_keyboard))))
        (should (equal (mapcar (lambda (b) (plist-get b :text)) row) '("Allow" "Reject")))
        (+test-telegram-bot-press (plist-get (nth 1 row) :callback_data) (plist-get sent :message_id))
        (+test-telegram-wait (lambda () pressed) "the press")
        (should (equal pressed '((reject perm))))
        (should (+test-telegram-bot-calls-of "answerCallbackQuery"))
        ;; An old message's button.
        (+test-telegram-bot-press "999:0" 12345)
        (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageReplyMarkup")) "buttons gone")
        (should (string-search "before Emacs started"
                               (plist-get (car (last (+test-telegram-bot-calls-of "answerCallbackQuery"))) :text)))))))

(ert-deftest telegram-bot/buttons-fit-a-phone ()
  "As many buttons a row as a phone shows uncut, by the widest: three when
each fits 7 columns, two when 14, else one. A label too long for a row
of its own cut to fit, \"…\" at its end; cut alike another, numbered by
its place first, so each still tells its option apart."
  (should (= (+my/telegram-bot-per-row '("Allow" "Reject" "pbk.237")) 3))
  (should (= (+my/telegram-bot-per-row '("Allow" "Reject (C-c C-c)")) 1))
  (should (= (+my/telegram-bot-per-row '("Yes (y)" "No (C-c C-c)")) 2))
  (should (= (+my/telegram-bot-per-row '("Yes, and don't ask again for git log commands (!)")) 1))
  (should (= (+my/telegram-bot-per-row nil) 3))
  (should (equal (+my/telegram-bot-short-labels '("Yes (y)" "No (C-c C-c)" "Yes, and don't ask again for git log commands (!)"))
                 '("Yes (y)" "No (C-c C-c)" "Yes, and don't ask again for…")))
  ;; Alike once cut: numbered.
  (let ((shorts (+my/telegram-bot-short-labels
                 '("Yes" "Yes, and always allow access to src/ from this project"
                   "Yes, and always allow access to docs/ from this project"))))
    (should (equal shorts '("Yes" "2. Yes, and always allow acce…" "3. Yes, and always allow acce…")))
    (dolist (short shorts)
      (should (<= (string-width short) (alist-get 1 +test-telegram-phone))))))

(ert-deftest telegram-bot/a-button-s-popup ()
  "A button of `+my/telegram-bot-button-functions' answered with a popup
\(`+my/telegram-bot-popup'): what the bot says meanwhile shown there, cut
to 200 characters, nothing sent; nothing said, no text. Without one: no
popup, what it says sent where it was pressed."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let ((+my/telegram-bot-button-functions
           (list (lambda (data _chat _id)
                   (pcase data
                     ("pop:two" (+my/telegram-bot-popup (lambda () (+my/telegram-bot-say "Done.") (+my/telegram-bot-say "Also this."))))
                     ("pop:long" (+my/telegram-bot-popup (lambda () (+my/telegram-bot-say (make-string 250 ?x)))))
                     ("pop:none" (+my/telegram-bot-popup #'ignore))
                     ("say" (+my/telegram-bot-say "Said.") t)))))
          (popup (lambda (data)
                   (+test-telegram-bot-press data 12345)
                   (let* ((id (format "cb%d" +test-telegram-bot--update-id))
                          (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                                       (+test-telegram-bot-calls-of "answerCallbackQuery")))))
                     (+test-telegram-wait answer "the press answered")
                     (funcall answer)))))
      (should (equal (funcall popup "pop:two") (list :callback_query_id (format "cb%d" +test-telegram-bot--update-id)
                                                     :text "Done. Also this.")))
      (let ((text (plist-get (funcall popup "pop:long") :text)))
        (should (= (length text) 200))
        (should (string-suffix-p "x…" text)))
      (should-not (plist-member (funcall popup "pop:none") :text))
      (+test-telegram-settle 0.1)
      (should-not (+test-telegram-bot-calls-of "sendMessage"))
      (should-not (plist-member (funcall popup "say") :text))
      (+test-telegram-wait (lambda () (member "Said." (+test-telegram-bot--sent-texts))) "said where pressed"))))

(ert-deftest telegram-bot/edited-and-answered-elsewhere ()
  "An edit: the message's text changed, its buttons gone; answered in
Emacs: said under its text. Asked before its id came: done once it did."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let ((handle (+my/telegram-bot-send "Allow?" :buttons '(("Yes")))))
      (+my/telegram-bot-answered handle "answered in Emacs")
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the edit")
      (let ((edit (car (+test-telegram-bot-calls-of "editMessageText"))))
        (should (equal (plist-get edit :message_id) (plist-get (+test-telegram-bot-last-sent) :message_id)))
        (should (equal (plist-get edit :text) "Allow?\n\n— answered in Emacs"))
        (should-not (plist-get edit :reply_markup))))))

(ert-deftest telegram-bot/sent-again-as-last-edited ()
  "Its buttons changed by an edit: sent again (/status) with those, a
press on them as on the first."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let* (pressed
           (handle (+my/telegram-bot-send "Which?" :buttons '((("main" . main)) (("next" . next)))
                                          :callback (lambda (value _about) (push value pressed)))))
      (+test-telegram-wait (lambda () (+my/telegram-bot-message-id handle)) "its id")
      (+my/telegram-bot-edit handle "Which? main" :buttons '((("✓ main" . main)) (("next" . next))))
      (+my/telegram-bot-resend handle)
      (+test-telegram-bot--wait-sent 2)
      (let* ((sent (+test-telegram-bot-last-sent))
             (buttons (apply #'append (plist-get (plist-get sent :reply_markup) :inline_keyboard))))
        (should (equal (plist-get sent :text) "Which? main"))
        (should (equal (mapcar (lambda (b) (plist-get b :text)) buttons) '("✓ main" "next")))
        (+test-telegram-bot-press (plist-get (nth 1 buttons) :callback_data) (plist-get sent :message_id))
        (+test-telegram-wait (lambda () pressed) "the press")
        (should (equal pressed '(next)))))))

(ert-deftest telegram-bot/not-set-up ()
  (+test-telegram-with
    (should-error (+my/telegram-bot-send "Hi") :type 'user-error)))

;; ====== THE RATE ======

(ert-deftest telegram-bot/the-rate ()
  "At most +my/telegram-bot-rate in its window: the rest wait their turn;
Telegram's 429: again after its retry_after."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (let ((+my/telegram-bot-rate 2) (+my/telegram-bot-rate-window 0.3))
      (dotimes (n 3) (+my/telegram-bot-send (format "message %d" n)))
      (+test-telegram-settle 0.1)
      (should (= (length (+test-telegram-bot-calls-of "sendMessage")) 2))
      (+test-telegram-bot--wait-sent 3))
    (push '("sendMessage" . (:ok nil :error_code 429 :description "Too Many Requests" :parameters (:retry_after 0)))
          +test-telegram-bot-replies)
    (+my/telegram-bot-send "again")
    ;; The call refused (429), then the same again.
    (+test-telegram-wait (lambda () (= (length (seq-filter (lambda (text) (equal text "again"))
                                                          (+test-telegram-bot--sent-texts)))
                                       2))
                         "sent again after its 429")))

;; ====== FORGETTING IT ======

(ert-deftest telegram-bot/forgotten ()
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t))
              ((symbol-function 'message) #'ignore))
      (+my/telegram-bot-forget))
    (should-not (+my/telegram-bot-polling-p))
    (should-not (+test-telegram--keyring-get :host "api.telegram.org" :user "stand_in_emacs_bot"))
    (should-not (file-exists-p +my/telegram-bot-file))
    (should-not (+my/telegram-bot-paired-p))))

(ert-deftest telegram-bot/its-token-kept-where-its-options-say ()
  "This config keeps the token in its keyring, asked for as the keyring
asks; other functions given, the bot asks, keeps, reads and deletes it
through them alone, the keyring untouched."
  (+test-telegram-with
    (should (eq +my/telegram-bot-token-get-function #'+my/keyring-get))
    (should (eq +my/telegram-bot-token-save-function #'+my/keyring-save))
    (should (eq +my/telegram-bot-token-delete-function #'+my/keyring-delete))
    (should (eq +my/telegram-bot-token-read-function #'+my/keyring-read-secret))
    (let* ((kept nil)
           (asked nil)
           (+my/telegram-bot-token-get-function
            (cl-function (lambda (&key host user) (cdr (assoc (list host user) kept)))))
           (+my/telegram-bot-token-save-function
            (cl-function (lambda (&key host user secret) (push (cons (list host user) secret) kept) t)))
           (+my/telegram-bot-token-delete-function
            (cl-function (lambda (&key host user) (setq kept (assoc-delete-all (list host user) kept)))))
           (+my/telegram-bot-token-read-function
            (lambda (prompt confirm) (push (list prompt confirm) asked) +test-telegram-bot-token)))
      (should (equal (eval (cadr (interactive-form #'+my/telegram-bot-setup)) t) (list +test-telegram-bot-token)))
      (should (string-prefix-p "Your bot's token" (car (car asked))))
      (+test-telegram-bot-setup-code)
      (should (equal kept (list (cons '("api.telegram.org" "stand_in_emacs_bot") +test-telegram-bot-token))))
      (should-not +test-telegram-keyring)
      (setq +my/telegram-bot--token nil)
      (should (equal (+my/telegram-bot--token-get) +test-telegram-bot-token))
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t))
                ((symbol-function 'message) #'ignore))
        (+my/telegram-bot-forget))
      (should-not kept))))

(ert-deftest telegram-bot/its-token-in-auth-source-by-default ()
  "bot.el's own keeping (its options' defaults): auth-source, the token
saved in a file of `auth-sources' (port 443), read from it; one kept
already stays, said; deleting it, which a file can't, said."
  (require 'auth-source)
  (let* ((file (make-temp-file (+test-tmp-file "telegram/authinfo-")))
         (auth-sources (list file))
         (auth-source-save-behavior t)
         (auth-source-netrc-use-gpg-tokens 'never)
         (inhibit-message t)
         (warned nil))
    (cl-letf (((symbol-function 'display-warning) (lambda (_type text &rest _) (push text warned))))
      (should (+my/telegram-bot-auth-source-save :host "api.telegram.org" :user "my_bot" :secret "123:abc"))
      (should (string-search "machine api.telegram.org login my_bot port 443 password 123:abc"
                             (with-temp-buffer (insert-file-contents file) (buffer-string))))
      (should (equal (+my/telegram-bot-auth-source-get :host "api.telegram.org" :user "my_bot") "123:abc"))
      (should-not (+my/telegram-bot-auth-source-get :host "api.telegram.org" :user "other_bot"))
      (should-error (+my/telegram-bot-auth-source-save :host "api.telegram.org" :user "my_bot" :secret "456:def")
                    :type 'user-error)
      (should (equal (+my/telegram-bot-auth-source-get :host "api.telegram.org" :user "my_bot") "123:abc"))
      (should-not warned)
      (should-not (+my/telegram-bot-auth-source-delete :host "api.telegram.org" :user "my_bot"))
      (should (string-search file (car warned))))))

(ert-deftest telegram-bot/its-token-never-saved-in-macos-keychain ()
  "auth-source can't write macOS's Keychain (its create is a TODO calling
`debug'): left out of `auth-sources' when saving; none left that can
write, not kept, said."
  (require 'auth-source)
  (let ((auth-sources '(macos-keychain-internet macos-keychain-generic "~/no-such-authinfo"))
        (created nil))
    (cl-letf (((symbol-function 'auth-source-search)
               (lambda (&rest spec)
                 (when (plist-get spec :create)
                   (push auth-sources created))
                 nil)))
      (should-error (+my/telegram-bot-auth-source-save :host "api.telegram.org" :user "my_bot" :secret "123:abc")
                    :type 'user-error))
    (should (equal created '(("~/no-such-authinfo"))))))

(ert-deftest telegram-bot/started-with-emacs-if-set-up ()
  (+test-telegram-with
    (let ((timer-idle-list nil))
      (+my/telegram-bot-start-h)
      (timer-event-handler (car timer-idle-list))
      (should-not (+my/telegram-bot-polling-p))
      (+test-telegram-bot-paired)
      (+my/telegram-bot-stop)
      (+my/telegram-bot-start-h)
      (timer-event-handler (car timer-idle-list))
      (should (+my/telegram-bot-polling-p)))))

;; ====== CURL ======

(ert-deftest telegram-bot/curl-reads-its-configuration-on-stdin ()
  "curl's command line: -K - alone (the token never there); its stdin: the
URL with the token, the body as JSON; its answer parsed; no answer: nil.
The token in nothing said."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "telegram/curl-") t)))
         (curl (expand-file-name "curl" dir))
         (+my/telegram-bot-curl-program curl)
         (+my/telegram-bot--token "123:SECRET-TOKEN"))
    (with-temp-file curl
      (insert "#!/bin/sh\n"
              "echo \"$*\" > \"$(dirname \"$0\")/args\"\n"
              "cat > \"$(dirname \"$0\")/config\"\n"
              "printf '{\"ok\":true,\"result\":{\"message_id\":7,\"text\":\"hi\"}}'\n"))
    (set-file-modes curl #o755)
    (let (answer)
      (+my/telegram-bot--curl "sendMessage" '(:chat_id 4242 :text "He said \"hi\"") (lambda (a) (setq answer (or a :none))))
      (+test-telegram-wait (lambda () answer) "curl's answer")
      (should (equal answer '(:ok t :result (:message_id 7 :text "hi")))))
    (let ((args (with-temp-buffer (insert-file-contents (expand-file-name "args" dir)) (buffer-string)))
          (config (with-temp-buffer (insert-file-contents (expand-file-name "config" dir)) (buffer-string))))
      (should (equal (string-trim args) "-K -"))
      (should (string-search "url = \"https://api.telegram.org/bot123:SECRET-TOKEN/sendMessage\"" config))
      (should (string-search "data-binary = \"{\\\"chat_id\\\":4242,\\\"text\\\":\\\"He said \\\\\\\"hi\\\\\\\"\\\"}\"" config)))
    ;; Failing: no answer.
    (with-temp-file curl (insert "#!/bin/sh\ncat >/dev/null\nexit 6\n"))
    (let (answer (done nil))
      (+my/telegram-bot--curl "getMe" nil (lambda (a) (setq answer a done t)))
      (+test-telegram-wait (lambda () done) "curl failing")
      (should-not answer))
    (should (equal (+my/telegram-bot-redact "bot123:SECRET-TOKEN/getMe failed") "bot[redacted]/getMe failed"))))

(ert-deftest telegram-bot/curl-multipart-for-a-file ()
  "A file: multipart, the file by its path, the other fields as strings."
  (let ((+my/telegram-bot--token "1:T"))
    (let ((config (+my/telegram-bot--curl-config "sendDocument" '(:chat_id 4242 :document (:file "/tmp/a.log") :caption "@everyone look") 20)))
      (should (string-search "form = \"document=@/tmp/a.log\"" config))
      (should (string-search "form-string = \"caption=@everyone look\"" config))
      (should (string-search "form-string = \"chat_id=4242\"" config))
      (should-not (string-search "data-binary" config)))))
