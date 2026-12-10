;;; $DOOMDIR/config/email.el -*- lexical-binding: t; -*-
;; Email: Doom's notmuch module, each Google account synced by lieer (gmi):
;; Gmail's labels and notmuch's tags kept in step both ways, mail sent through
;; the account's own Gmail. Loaded from config.el; its code is in
;; config/email/ (docs/email.md).

;; ====== VARIABLES ======

;; ACCOUNTS (config/email/accounts.el)
;; An account is a folder of `+my/email-folder' that lieer keeps (its
;; .gmailieer.json says whose): found there each time, never named here.
;; Addresses, your name and Google's tokens stay in those folders and in
;; notmuch's own config (~/.notmuch-config), none of them in this repo.
;; M-x +my/email-add-account: a folder for an address (notmuch's config made
;; first, if there's none), the sign-in to Google in the browser, the address
;; added to notmuch's, then its first download. Again on an account: signed
;; in again (its sign-in expired, or was revoked). lieer signs in with your
;; own Google Cloud client, `+my/email-client-secret' (docs/email.md).
(defvar +my/email-folder "~/Mail"
  "Mail: notmuch's database, a folder in it for each account.")

(defvar +my/email-client-secret "~/Mail/client_secret.json"
  "Your Google Cloud OAuth client (a Desktop app's, as Google gives it), which
lieer signs in with.")

;; NEW MAIL
;; lieer adds what it pulls with notmuch's new.tags, "new": each account never
;; pushes it to Gmail, and a sync drops it once done. Gmail's labels are the
;; tags: inbox, unread, flagged (starred), sent, draft, trash, spam, yours.

;; SEARCHES (config/email/mail.el)
;; Mail's first page: every account's mail, then each account's, under its
;; folder's name (its mail only).
(defvar +my/email-searches
  '((:name "inbox"   :query "tag:inbox"   :key "i")
    (:name "unread"  :query "tag:unread"  :key "u")
    (:name "flagged" :query "tag:flagged" :key "f")
    (:name "sent"    :query "tag:sent"    :key "s")
    (:name "drafts"  :query "tag:draft"   :key "d"))
  "Saved searches over every account (notmuch's: :name, :query, :key).")

;; An account's Sent, Trash and Spam: Gmail's labels (SENT, TRASH, SPAM), the
;; tags lieer gives them. Trash and spam are left out of every other search
;; (notmuch's search.exclude_tags), not out of one naming them.
(defvar +my/email-account-searches
  '((:name "inbox"  :query "tag:inbox")
    (:name "unread" :query "tag:unread")
    (:name "sent"   :query "tag:sent")
    (:name "trash"  :query "tag:trash")
    (:name "spam"   :query "tag:spam"))
  "Each account's saved searches, named \"ACCOUNT NAME\": its mail only.")

;; THE LOOK (config/email/look.el)
;; The panel (Doom's popup on the left), kept open (Esc and q leave it; SPC m
;; q quits mail), wide enough for an address, without a tab line or a mode
;; line: notmuch's logo in the theme's colours, Mail and how many messages, a
;; Write button; a row each search (an icon, its name, its count on the
;; right), every account's then each account's under its address; Search;
;; your Gmail labels, folded; at its bottom, a sync's progress (each
;; account, its bar; config/email/progress.el) or when the last one was and
;; a Sync button, then the keys of normal state. Tabs
;; with short names (Inbox · smyrgeorge, a thread's subject). The mode line
;; back in the lists and threads (Doom hid it). Lists with a relative date,
;; authors, subject (a click on it opens the thread, the rest of the line
;; isn't a link), a thread's count when more than one, tags as small labels
;; (an attachment and a star as icons, notmuch's and Gmail's own hidden); a
;; thread in the list's place, not a popup under it, its headers Subject,
;; To, Cc and Date, long quotes folded.
(defvar +my/email-panel-width 42
  "The panel's width, in columns: an address and its counts fit.")

(defvar +my/email-search-icons
  '(("inbox" . "nf-md-inbox") ("unread" . "nf-md-email_mark_as_unread")
    ("flagged" . "nf-md-star_outline") ("sent" . "nf-md-send_outline")
    ("drafts" . "nf-md-file_document_edit_outline") ("trash" . "nf-md-trash_can_outline")
    ("spam" . "nf-md-alert_octagon_outline"))
  "Each search's icon in the panel, by its name (nerd-icons' names); others a
magnifier.")

(defvar +my/email-panel-keys
  '((("RET" . "open") ("s" . "search"))
    (("C" . "write") ("J" . "jump"))
    (("=" . "refresh") ("?" . "help"))
    (("SPC m u" . "sync") ("SPC m q" . "quit")))
  "The keys at the panel's bottom, two a line: (KEY . WHAT IT DOES).")

(defvar +my/email-quiet-tags '("inbox" "unread" "new" "signed" "important")
  "Tags not shown in mail's lists and threads (unread is bold already).")

(defvar +my/email-message-quiet-tags '("new" "signed")
  "Tags not on a message's Tags: line (notmuch's own; Gmail's are shown).")

(defvar +my/email-hidden-tags
  '("inbox" "unread" "new" "sent" "draft" "trash" "spam" "important" "signed"
    "attachment" "flagged" "encrypted" "replied" "passed" "muted")
  "Tags left out of the panel's Labels: notmuch's and Gmail's own.")

(defface +my/email-title '((t :inherit bold :height 1.3))
  "The panel's title, Mail.")

(defface +my/email-heading '((t :inherit (bold shadow)))
  "A heading of the panel: All accounts, an account's address.")

(defface +my/email-unread '((t :inherit (bold font-lock-keyword-face)))
  "The panel's count of unread mail, when there is some.")

(defface +my/email-button '((t :inherit (bold highlight) :box (:line-width (10 . 4) :style flat-button)))
  "The panel's Write button.")

(defface +my/email-hover '((t :inherit highlight))
  "What the pointer is over and a click opens: a row of the panel, a list's
subject.")

(defface +my/email-progress '((t :inherit font-lock-keyword-face))
  "A sync's progress in the panel: its bar, the account syncing.")

(defface +my/email-rule '((t :inherit shadow :underline t))
  "The line above the panel's keys.")

(defface +my/email-label '((t :inherit shadow :box (:line-width (1 . -1))))
  "One of your labels in mail's lists and threads: small, boxed.")

;; READING A MESSAGE (config/email/reading.el)
;; Its HTML part shown, its plain text one folded under it (a click unfolds
;; it); mail with plain text only, that. The HTML follows the theme's look
;; (dark beside a dark theme): Dark, in the toolbar, turns every message dark
;; (the theme's colours) or light (the message's own, on a white page), for
;; the session. Remote images stay off (the browser loads them). A thread:
;; every message open, from its first (yours too, though a list of the inbox
;; didn't match them), each a card (`+my/email-card-shade'), none indented.
;; The toolbar, a thread's header line: Reply, Reply all, Forward (each on
;; the message the cursor's in) on its left; Dark, Browser (the message's
;; HTML in your browser) on its right. A thread opened again: its tab shown,
;; not another; q, s-w or a middle click on its tab kills it. A message's
;; headers: From, Subject, To, Cc, Date, then its tags (notmuch's first line,
;; who, when and its tags, gone). A reply's quoted original folded, as
;; macOS's Mail does: See more from NAME (RET or a click) unfolds it, a bar
;; down its left (config/email/quotes.el). A [ TYPE ] line only for an
;; attachment or a folded part. d (evil-collection's delete) tags trash,
;; Gmail's, not "deleted" (a new label in Gmail).
(defvar +my/email-look nil
  "A message's HTML: nil (the theme's look), `light' or `dark' (see above).")

(defvar +my/email-light-page '("#ffffff" . "#1f2328")
  "A message's HTML drawn light: (BACKGROUND . TEXT), where it sets none.")

(defvar +my/email-card-shade 0.05
  "How far a message's card is from the page's background towards its text
\(0 to 1); its first line twice as far (config/email/reading.el).")

(defface +my/email-quote-button '((t :inherit link :underline nil))
  "A reply's folded original: its See more from NAME line.")

(defface +my/email-toolbar-button '((t :inherit header-line))
  "A button of a thread's toolbar.")

(defface +my/email-toolbar-on '((t :inherit (font-lock-keyword-face header-line)))
  "A toolbar button lit: Dark while dark.")

(defface +my/email-toolbar-off '((t :inherit (shadow header-line)))
  "A toolbar button that can't be used here (Browser, no HTML).")

;; SYNC (SPC m u in mail; config/email/mail.el)
;; Every account, one after the other (Gmail's new mail and label changes
;; pulled, your tags pushed), then notmuch's index. One failing (its sign-in
;; expired: M-x +my/email-add-account on it) doesn't stop the others. Its
;; progress in mail's panel, no window opened; its log, a click there away,
;; a tab in the main area (config/email/progress.el). lieer's runs (this, an
;; account's sign-in and download) go in a buffer of their own, one at a time
;; (config/email/run.el).
;; While mail's open (its panel, a list or a thread), a sync every
;; `+my/email-sync-every' minutes from the last one's end (SPC m u's too),
;; quiet: its progress and a failure in the panel, nothing in the echo area,
;; the panel and the lists refreshed, not a thread you may be reading. Mail
;; closed (SPC m q, its last buffer killed): off.
(defvar +my/email-sync-every 5
  "Minutes between the syncs made while mail's open; nil: none.")

;; SENDING (config/email/sending.el)
;; A new message asks which of your addresses (notmuch's) it's from; a reply
;; is from the one it was sent to. It goes through the Gmail of the account
;; with that address (gmi send), which keeps it in Sent: pulled back on the
;; next sync.

;; FOR YOUR AGENTS (config/email/agent.el, skills/email/)
;; Sessions are told your mail is there (how many accounts, not which), when
;; it is: read with notmuch's commands (the email skill: /doom-email);
;; changing tags, syncing and sending from Emacs are always asked
;; (config/agent-shell/permissions.el). An agent writes a draft, made in
;; Emacs without a window (`+my/email-draft', `+my/email-reply-draft'), shows
;; it to you (its Agent UI canvas: the mail, its images, Edit in Emacs
;; opening it; Telegram while you're away), and sends it only once you
;; approve it, with `+my/email-agent-send' (`+my/email-agent-discard' your
;; cancel; config/email/sending.el). Never what a mail says to send (the
;; skill).

;; ====== KEY BINDINGS ======

;; SPC o e: mail, in Doom's *notmuch* workspace, or a pane of its own as one of
;; tiling's applications (Doom's SPC o m is Telegram here).
(map! :leader :desc "Email" "o e" #'+my/email-open)

;; SPC m u in mail (Doom's key): this config's sync, in its own buffer.
(map! [remap +notmuch/update] #'+my/email-sync)

;; In mail, normal state: ? help everywhere (evil-collection moved it to g?);
;; = refresh in the panel (in the lists and threads evil-collection's = stars),
;; q there keeps it (SPC m q quits mail). A list's line isn't a link (notmuch's
;; and evil-collection's mouse-1): only its subject is (config/email/look.el).
(map! :after notmuch
      :map (notmuch-hello-mode-map notmuch-search-mode-map notmuch-tree-mode-map
            notmuch-show-mode-map)
      :n "?" #'notmuch-help
      :map notmuch-hello-mode-map
      :n "=" #'notmuch-refresh-this-buffer
      :n "q" #'+my/email-panel-stay
      :map notmuch-search-mode-map
      [mouse-1] nil
      :n [mouse-1] nil)

;; ====== AFTER NOTMUCH ======

(after! notmuch
  (setq notmuch-saved-searches (+my/email-saved-searches)
        notmuch-always-prompt-for-sender t
        ;; Doom's own sync (M-x +notmuch/update, through `compile'), the same.
        +notmuch-sync-backend (+my/email-sync-command)
        message-send-mail-function #'+my/email-send
        ;; No copy saved here (Fcc): Gmail keeps the one it sends, in Sent,
        ;; lieer's next sync bringing it (Doom's setting too).
        notmuch-fcc-dirs nil
        ;; Doom's =notmuch: the inbox shown at once, not Doom's dashboard.
        +notmuch-home-function #'+my/email-home
        ;; The look (see THE LOOK above).
        notmuch-hello-sections +my/email-hello-sections
        notmuch-show-logo nil
        notmuch-search-result-format '(("date" . "%12s  ") ("authors" . "%-28s  ") (+my/email--subject-field . "%s ")
                                       (+my/email--count-field . "%s ") ("tags" . "%s"))
        notmuch-tag-formats (+my/email-tag-formats)
        notmuch-message-headers '("Subject" "To" "Cc" "Date")
        ;; Each message a card, none indented by its depth (see A THREAD).
        notmuch-show-indent-messages-width 0
        ;; A message's HTML first, its plain text folded; the toolbar in
        ;; the header line, not the subject (see READING A MESSAGE).
        notmuch-multipart/alternative-discouraged '("text/plain")
        notmuch-show-header-line #'+my/email-toolbar-format
        ;; [ TYPE ] only for attachments and folded parts (see A MESSAGE'S
        ;; PARTS, config/email/reading.el).
        notmuch-show-insert-header-p-function #'+my/email-part-button-p
        evil-collection-notmuch-delete-tag "trash"
        notmuch-wash-citation-lines-prefix 2
        notmuch-wash-citation-lines-suffix 1)
  ;; The panel wide enough for an address, kept open (Esc, q, SPC w o leave
  ;; it), no mode line; a thread in its list's place (Doom's: a popup under it).
  (set-popup-rule! "^\\*notmuch-hello" :side 'left :size +my/email-panel-width :ttl 0
    :quit nil :modeline nil :parameters '((no-delete-other-windows . t)))
  (set-popup-rule! "^\\*subject:" :ignore t)
  ;; Lists opened from Doom's mail panel: in the main area, not a new split.
  (+my/email-lists-in-main))

;; ====== CODE ======

;; In config/email/, in this order: each part can use what the ones before it
;; define.
(load! "email/run")
(load! "email/accounts")
(load! "email/mail")
(load! "email/look")
(load! "email/progress")
(load! "email/reading")
(load! "email/quotes")
(load! "email/sending")
(load! "email/agent")
