;;; $DOOMDIR/config/calendar/google.el -*- lexical-binding: t; -*-
;; Google Calendar's sign-in (see config/calendar.el): org-gcal's, through
;; oauth2-auto (its provider `org-gcal', each token by an address), with your
;; Google Cloud client read from its file as it's needed, and each account's
;; token in the system's keyring, never a file. Loaded from config/calendar.el.

;; oauth2-auto is changed for org-gcal's provider only (others are its own):
;; - its client: yours, from `+my/calendar-client-secret' (the email's), read
;;   each time oauth2-auto asks for it (a sign-in, an hour's refresh), never
;;   kept in a variable or copied (org-gcal's `org-gcal-client-id' and
;;   `-secret' stay unset);
;; - its tokens: the refresh token (what stays signed in) in the keyring, by
;;   the address (lower case) at `+my/calendar--keyring-host'; the access
;;   token (an hour's) in memory only. oauth2-auto's GPG file
;;   (`oauth2-auto-plstore') never written;
;; - Google's page always asks you to allow it (prompt=consent): an account
;;   that had allowed it before got no refresh token from Google otherwise,
;;   and oauth2-auto failed;
;; - the browser opened by `+my/calendar-sign-in' only: an account not
;;   signed in, or whose sign-in expired (its refresh refused), is an error
;;   saying so, where oauth2-auto would open Google's page by itself (in the
;;   middle of a sync).

(defvar oauth2-auto-plstore)
(defvar url-request-method)             ; url.el's, maybe not loaded yet:
(defvar url-request-data)               ; bound dynamically, as it reads them
(defvar url-request-extra-headers)
(declare-function aio-listen "aio")
(declare-function oauth2-auto-force-reauth "oauth2-auto")
(declare-function +my/email-accounts "accounts")

(defconst +my/calendar--provider 'org-gcal
  "oauth2-auto's provider org-gcal signs in with.")

(defconst +my/calendar--keyring-host "calendar.google.com"
  "The keyring's host for each account's token, its user the address.")

(defvar +my/calendar--check-url
  "https://www.googleapis.com/calendar/v3/users/me/calendarList?maxResults=1"
  "What a sign-in asks Google Calendar for, to check it answers.")

;; ====== YOUR GOOGLE CLOUD CLIENT ======

(defun +my/calendar--client-file ()
  "The Google Cloud client's file: the calendar's, else the email's."
  (let ((file (or +my/calendar-client-secret (bound-and-true-p +my/email-client-secret))))
    (and file (expand-file-name file))))

(defun +my/calendar--client ()
  "Your Google Cloud client, read from its file now: its \"installed\" (a
Desktop app's) or \"web\" part, an alist. A user error saying what's wrong."
  (let ((file (+my/calendar--client-file)))
    (unless (and file (file-readable-p file))
      (user-error "No Google Cloud client at %s: the email's, see docs/calendar.md"
                  (if file (abbreviate-file-name file) "`+my/calendar-client-secret'")))
    (let* ((json (ignore-errors
                   (json-parse-string (with-temp-buffer
                                        (insert-file-contents file)
                                        (buffer-string))
                                      :object-type 'alist)))
           (client (and (consp json) (or (alist-get 'installed json) (alist-get 'web json)))))
      (unless (seq-every-p (lambda (key)
                             (let ((value (alist-get key client)))
                               (and (stringp value) (not (string-empty-p value)))))
                           '(client_id client_secret))
        (user-error "%s isn't a Google Cloud OAuth client's JSON (docs/calendar.md)"
                    (abbreviate-file-name file)))
      client)))

;; ====== OAUTH2-AUTO, FOR ORG-GCAL ======

(defun +my/calendar--provider-info-a (fn provider)
  "oauth2-auto's data for PROVIDER (FN's); org-gcal's: your client's, read
now, and the calendar's scope."
  (if (not (eq provider +my/calendar--provider))
      (funcall fn provider)
    (let ((client (+my/calendar--client)))
      `((authorize_url . ,(or (alist-get 'auth_uri client) "https://accounts.google.com/o/oauth2/auth"))
        (token_url . ,(or (alist-get 'token_uri client) "https://oauth2.googleapis.com/token"))
        (scope . ,+my/calendar-google-scope)
        (client_id . ,(alist-get 'client_id client))
        (client_secret . ,(alist-get 'client_secret client))))))

(defun +my/calendar--browser-request-a (args)
  "ARGS of oauth2-auto's sign-in in the browser; org-gcal's: Google asked
for a refresh token each time (prompt=consent), oauth2-auto's own alert left
out (`+my/calendar-sign-in' says it)."
  (pcase-let ((`(,provider ,url-key ,data-keys ,extra . ,_) args))
    (if (eq provider +my/calendar--provider)
        (list provider url-key data-keys (cons '(prompt . "consent") extra) t)
      args)))

(defvar +my/calendar--signing-in nil
  "Non-nil while `+my/calendar-sign-in' starts Google's sign-in: the only
time org-gcal's provider opens it.")

(defun +my/calendar--authenticate-a (fn username provider)
  "oauth2-auto's sign-in in the browser (FN) for USERNAME at PROVIDER;
org-gcal's from `+my/calendar-sign-in' only, else an error saying to run it."
  (if (or +my/calendar--signing-in (not (eq provider +my/calendar--provider)))
      (funcall fn username provider)
    (error "%s isn't signed in to Google Calendar, or its sign-in expired: M-x +my/calendar-sign-in"
           username)))

(defvar +my/calendar--tokens (make-hash-table :test #'equal)
  "Each account's tokens this session, by address (lower case):
oauth2-auto's plist (:access-token, :refresh-token, :expiration).")

(declare-function +my/calendar--account-for "sync")

(defun +my/calendar--key (address)
  "ADDRESS as tokens are kept by: trimmed, lower case."
  (downcase (string-trim address)))

(defun +my/calendar--saved (key)
  "The tokens saved for the account KEY (`+my/calendar--key'): this
session's, else the refresh token in the keyring, else nil."
  (or (gethash key +my/calendar--tokens)
      (when-let* ((refresh (+my/keyring-get :host +my/calendar--keyring-host :user key)))
        (puthash key (list :refresh-token refresh) +my/calendar--tokens))))

(defun +my/calendar--read-a (fn username provider)
  "oauth2-auto's saved tokens for USERNAME at PROVIDER (FN's); org-gcal's:
this session's, else the refresh token in the keyring (oauth2-auto gets an
access token with it), else nil."
  (if (not (eq provider +my/calendar--provider))
      (funcall fn username provider)
    (+my/calendar--saved (+my/calendar--key username))))

(defun +my/calendar--write-a (fn username provider plist)
  "Save oauth2-auto's tokens PLIST for USERNAME at PROVIDER (FN); org-gcal's:
its refresh token in the keyring when it's a new one, the rest in memory."
  (if (not (eq provider +my/calendar--provider))
      (funcall fn username provider plist)
    (let* ((key (+my/calendar--key username))
           (refresh (plist-get plist :refresh-token)))
      (unless (equal refresh (plist-get (gethash key +my/calendar--tokens) :refresh-token))
        (+my/keyring-save :host +my/calendar--keyring-host :user key :secret refresh))
      (puthash key plist +my/calendar--tokens)
      plist)))

(defun +my/calendar--calendar-token-a (args)
  "ARGS of org-gcal's token functions, a calendar's id first: its
account's address instead (an account's own calendar's id is its address;
another's, its account's, as its file says)."
  (cons (+my/calendar--account-for (car args)) (cdr args)))

;; org-gcal asks for the token twice for each request it sends, and waits
;; for oauth2-auto's answer (`aio-wait-for'), which comes on a timer's turn
;; even when it has the token: Emacs held up to 0.05 s each time, eight
;; times a sync. This session's, while it hasn't expired, given at once.
(defun +my/calendar--access-token-a (fn address)
  "org-gcal's access token for ADDRESS's account (FN's, its calendar's id
made its account's address): this session's, while it hasn't expired, at
once; else FN's, oauth2-auto's."
  (let* ((plist (gethash (+my/calendar--key address) +my/calendar--tokens))
         (token (plist-get plist :access-token))
         (expiration (plist-get plist :expiration)))
    (if (and (stringp token) (numberp expiration) (<= (float-time) expiration))
        token
      (funcall fn address))))

(with-eval-after-load 'org-gcal
  (advice-add 'org-gcal--get-access-token :filter-args #'+my/calendar--calendar-token-a)
  ;; Inside the one above: its calendar's id already its account's address.
  (advice-add 'org-gcal--get-access-token :around #'+my/calendar--access-token-a '((depth . 50)))
  (advice-add 'org-gcal--refresh-token :filter-args #'+my/calendar--calendar-token-a))

(with-eval-after-load 'oauth2-auto
  (require 'json)                       ; oauth2-auto reads Google's answers with it
  (advice-add 'oauth2-auto--provider-info :around #'+my/calendar--provider-info-a)
  (advice-add 'oauth2-auto--browser-request :filter-args #'+my/calendar--browser-request-a)
  (advice-add 'oauth2-auto-authenticate :around #'+my/calendar--authenticate-a)
  (advice-add 'oauth2-auto--plstore-read :around #'+my/calendar--read-a)
  (advice-add 'oauth2-auto--plstore-write :around #'+my/calendar--write-a))

;; ====== ASKING GOOGLE, IN THE BACKGROUND ======

(defun +my/calendar--request (method url token data callback)
  "Send METHOD to URL in the background, with the access TOKEN (nil: none)
and DATA (a form's body, or nil). CALLBACK gets the answer's status code
\(nil: Google not reached), its JSON (alists, lists) and url.el's status
\(its :error)."
  (let ((url-request-method method)
        (url-request-data data)
        (url-request-extra-headers
         (append (and token `(("Authorization" . ,(concat "Bearer " token))))
                 (and data '(("Content-Type" . "application/x-www-form-urlencoded"))))))
    (condition-case err
        (url-retrieve url
                      (lambda (status)
                        (let ((buffer (current-buffer)))
                          (pcase-let ((`(,code . ,json) (unwind-protect (+my/calendar--response)
                                                          (kill-buffer buffer))))
                            (funcall callback code json status))))
                      nil t t)
      (error (funcall callback nil nil (list :error err))))))

(defun +my/calendar--unreached (status)
  "Why Google wasn't reached, from url.el's STATUS."
  (let ((err (plist-get status :error)))
    (format "Google not reached (%s)"
            (cond ((null err) "no answer")
                  ((and (consp err) (stringp (car (last err)))) (car (last err)))
                  (t (format "%s" err))))))

;; ====== AN ACCOUNT'S TOKEN, IN THE BACKGROUND ======
;; org-gcal asks oauth2-auto for a calendar's token as it sends each request
;; and waits for it; oauth2-auto refreshing it (each hour) waits for Google
;; too (`url-retrieve-synchronously'), Emacs held meanwhile. So the calendar
;; gets each account's token first, in the background: org-gcal then finds
;; it fresh.

(defconst +my/calendar--token-margin 300
  "Seconds before its expiry a token is refreshed: what a sync, or a push,
may take.")

(defun +my/calendar-signed-in-p (address)
  "Non-nil if ADDRESS's account was signed in to Google Calendar (its token
in the keyring, or this session's)."
  (and (+my/calendar--saved (+my/calendar--key address)) t))

(defun +my/calendar--fresh-token (address callback)
  "Call CALLBACK with ADDRESS's access token, fresh for a few minutes more:
this session's, else one asked of Google with the account's refresh token,
in the background. CALLBACK gets (TOKEN), or (nil WHY): WHY says what's
wrong (not signed in, its sign-in expired or revoked, Google not reached),
without a token or your client's secret."
  (let* ((key (+my/calendar--key address))
         (plist (+my/calendar--saved key))
         (expiration (plist-get plist :expiration)))
    (cond ((null plist)
           (funcall callback nil "not signed in: M-x +my/calendar-sign-in"))
          ((and expiration (plist-get plist :access-token)
                (> expiration (+ (float-time) +my/calendar--token-margin)))
           (funcall callback (plist-get plist :access-token)))
          (t (+my/calendar--refresh key plist callback)))))

(defun +my/calendar--refresh (key plist callback)
  "Ask Google for a new access token for the account KEY with its refresh
token (PLIST's), in the background: kept as oauth2-auto keeps it, then
CALLBACK as `+my/calendar--fresh-token' calls it."
  (if-let* ((client (condition-case err (+my/calendar--client)
                      (user-error (funcall callback nil (error-message-string err)) nil))))
      (+my/calendar--request
       "POST" (or (alist-get 'token_uri client) "https://oauth2.googleapis.com/token") nil
       (url-build-query-string `(("client_id" ,(alist-get 'client_id client))
                                 ("client_secret" ,(alist-get 'client_secret client))
                                 ("refresh_token" ,(plist-get plist :refresh-token))
                                 ("grant_type" "refresh_token")))
       (lambda (code json status)
         (let ((access (and (eql code 200) (consp json) (alist-get 'access_token json))))
           (if (not (stringp access))
               (funcall callback nil (+my/calendar--refresh-error code json status))
             (+my/calendar--write-a
              #'ignore key +my/calendar--provider
              (list :access-token access
                    :refresh-token (or (alist-get 'refresh_token json) (plist-get plist :refresh-token))
                    :expiration (+ (truncate (float-time))
                                   (let ((seconds (alist-get 'expires_in json)))
                                     (if (numberp seconds) seconds 3600)))))
             (funcall callback access)))))))

(defun +my/calendar--refresh-error (code json status)
  "Why Google gave no token (its answer's CODE, JSON; url.el's STATUS)."
  (let ((err (and (consp json) (alist-get 'error json))))
    (cond ((null code) (+my/calendar--unreached status))
          ((equal err "invalid_grant")
           "its sign-in expired, or was revoked: M-x +my/calendar-sign-in")
          ((stringp err)
           (format "Google refused its sign-in (%s%s)" err
                   (let ((said (alist-get 'error_description json)))
                     (if (stringp said) (concat ": " said) ""))))
          (t (format "Google refused its sign-in (%s)" code)))))

;; ====== SIGNING IN ======

(defun +my/calendar--read-address ()
  "An account's address, asked: the email's offered, another one typed."
  (let ((addresses (and (fboundp '+my/email-accounts)
                        (delq nil (mapcar (lambda (account) (plist-get account :address))
                                          (+my/email-accounts))))))
    (completing-read "Sign in to Google Calendar: " addresses)))

(defun +my/calendar-sign-in (address)
  "Sign ADDRESS's Google account in to Google Calendar, or again (its
sign-in expired, or was revoked): Google's sign-in in the browser, with your
Google Cloud client; its token kept in the keyring, then Google Calendar
asked, to check it answers."
  (interactive (list (+my/calendar--read-address)))
  (let ((address (string-trim address)))
    (unless (string-match-p "\\`[^@ \t]+@[^@ \t]+\\'" address)
      (user-error "Not an address: %S" address))
    (+my/calendar--client)              ; its file there and right, first
    (unless (require 'oauth2-auto nil t)
      (user-error (concat "Google Calendar's packages aren't installed: Doom's :app calendar"
                          " (init.el), doom sync, a restart")))
    (let ((promise (let ((+my/calendar--signing-in t))
                     (oauth2-auto-force-reauth (+my/calendar--key address) +my/calendar--provider))))
      (message "Calendar: sign in to %s in your browser" address)
      (aio-listen promise (lambda (result) (+my/calendar--signed-in address result))))
    nil))

(defun +my/calendar--signed-in (address result)
  "ADDRESS's sign-in ended with RESULT (aio's value function): its token
checked, or its failure said."
  (when-let* ((token (condition-case err
                          (plist-get (funcall result) :access-token)
                        (error (message "Calendar: %s not signed in: %s"
                                        address (+my/calendar--error-text err))
                               nil))))
    (+my/calendar--check address token)))

(defun +my/calendar--error-text (err)
  "ERR's message, never with what oauth2-auto puts in it of its request or
Google's answer (your client's secret, a code, a token): Google's error only."
  (let ((text (error-message-string err)))
    (cond ((string-prefix-p "OAuth error" text)
           (format "Google refused it (%s)"
                   (string-join
                    (seq-keep (lambda (key)
                                (and (string-match (format "(%s \\. \"\\([^\"]*\\)\")" key) text)
                                     (match-string 1 text)))
                              '("error" "error_description"))
                    ": ")))
          ((string-prefix-p "No refresh token" text) "Google gave no refresh token")
          (t text))))

;; ====== CHECKING IT ======

(defun +my/calendar--check (address token)
  "Ask Google Calendar for ADDRESS's first calendar with its access TOKEN,
then say whether it answered (signed in) or why not."
  (+my/calendar--request "GET" +my/calendar--check-url token nil
                         (lambda (code json status)
                           (message "%s" (+my/calendar--check-text address code json status)))))

(defun +my/calendar--response ()
  "The HTTP response in this buffer: (CODE . JSON), CODE its status (nil if
there's none), JSON its body (alists and lists) or nil."
  (save-excursion
    (goto-char (point-min))
    (cons (and (looking-at "HTTP/[0-9.]+ \\([0-9]+\\)")
               (string-to-number (match-string 1)))
          (and (re-search-forward "\r?\n\r?\n" nil t)
               (ignore-errors (json-parse-buffer :object-type 'alist :array-type 'list))))))

(defun +my/calendar--refusal (code json)
  "Why Google Calendar refused a request, from its answer (CODE, JSON):
`api-off' (the Google Calendar API off in your Google Cloud project),
`permission' (the calendar's permission not given), else its code and
message (a string)."
  (let* ((err (and (consp json) (alist-get 'error json)))
         (reasons (and (consp err)
                       (seq-keep (lambda (item) (and (consp item) (alist-get 'reason item)))
                                 (append (alist-get 'errors err) (alist-get 'details err))))))
    (cond ((seq-intersection reasons '("SERVICE_DISABLED" "accessNotConfigured")) 'api-off)
          ((seq-intersection reasons '("ACCESS_TOKEN_SCOPE_INSUFFICIENT" "insufficientPermissions"))
           'permission)
          (t (format "%s%s" code (let ((said (and (consp err) (alist-get 'message err))))
                                   (if (stringp said) (concat ": " said) "")))))))

(defun +my/calendar--refused-text (code json status)
  "Why a request to Google Calendar failed: its answer (CODE, JSON), or
url.el's STATUS (Google not reached)."
  (if (null code)
      (+my/calendar--unreached status)
    (pcase (+my/calendar--refusal code json)
      ('api-off (concat "the Google Calendar API is off in your Google Cloud project: turn it on"
                        " (docs/calendar.md)"))
      ('permission (concat "Google Calendar's permission not given: allow it (its scope on your"
                           " consent screen, docs/calendar.md), then M-x +my/calendar-sign-in again"))
      (text (format "Google Calendar refused it (%s)" text)))))

(defun +my/calendar--check-text (address code json status)
  "What checking ADDRESS's sign-in found, from Google Calendar's answer
\(CODE, JSON) or url.el's STATUS."
  (cond ((eql code 200) (format "Calendar: %s signed in" address))
        ((null code)
         (format "Calendar: %s signed in; Google Calendar not reached, to check it (%s)" address
                 (or (plist-get status :error) "no answer")))
        (t (pcase (+my/calendar--refusal code json)
             ('api-off
              (format (concat "Calendar: %s signed in, but the Google Calendar API is off in your"
                              " Google Cloud project: turn it on (docs/calendar.md)")
                      address))
             ('permission
              (format (concat "Calendar: %s signed in without Google Calendar's permission: allow it"
                              " (its scope on your consent screen, docs/calendar.md), then"
                              " M-x +my/calendar-sign-in again")
                      address))
             (text (format "Calendar: %s signed in, but Google Calendar refused it (%s)"
                           address text))))))
