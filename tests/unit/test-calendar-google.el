;;; tests/unit/test-calendar-google.el -*- lexical-binding: t; -*-
;; config/calendar/google.el: Google Calendar's sign-in, org-gcal's through
;; oauth2-auto (the real one), with your Google Cloud client read from its
;; file (a stand-in's), each account's refresh token in the keyring (a
;; stand-in), never a file. Google is a stand-in too: its token endpoint
;; (`url-retrieve-synchronously', oauth2-auto's) and Google Calendar
;; (`url-retrieve', the check after signing in); the browser (tests/helper.el
;; records the URL it's given) answers oauth2-auto's local listener as
;; Google's redirect would. No network.

(+test-load "config/emacs" "config/tiling" "config/calendar")

(defvar +my/email-client-secret nil)    ; config/email.el's, not loaded
(require 'oauth2-auto)
(require 'url-parse)

;; ====== STAND-INS ======

(defconst +test-gcal--client-id "1234-abc.apps.googleusercontent.com")
(defconst +test-gcal--client-secret "GOCSPX-the-client-secret")

(defun +test-gcal--client-file (&optional content)
  "A client's file (a Desktop app's JSON, as Google gives it; CONTENT
instead), in the temp folder."
  (let ((file (+test-tmp-file "gcal/client_secret.json")))
    (with-temp-file file
      (insert (or content
                  (json-serialize
                   `((installed . ((client_id . ,+test-gcal--client-id)
                                   (project_id . "emacs-1")
                                   (auth_uri . "https://accounts.google.com/o/oauth2/auth")
                                   (token_uri . "https://oauth2.googleapis.com/token")
                                   (client_secret . ,+test-gcal--client-secret)
                                   (redirect_uris . ["http://localhost"]))))))))
    file))

(defvar +test-gcal--keyring nil
  "The stand-in keyring: (((HOST . USER)) . SECRET).")

(defvar +test-gcal--saves 0
  "How many times the keyring was written.")

(defvar +test-gcal--token-requests nil
  "The token endpoint's requests, the latest first: (URL . PARAMS), PARAMS
an alist of strings.")

(defvar +test-gcal--token-answer nil
  "The token endpoint's answer to PARAMS: a function returning (STATUS . JSON).")

(defvar +test-gcal--calendar-answer nil
  "Google Calendar's answer: (STATUS . JSON), or nil (not reached).")

(defvar +test-gcal--checks nil
  "Google Calendar's requests: (URL . HEADERS), the latest first.")

(defun +test-gcal--tokens (params)
  "Google's token endpoint, as it answers PARAMS: a sign-in's code gives an
access and a refresh token, a refresh an access token only."
  (pcase (alist-get "grant_type" params nil nil #'equal)
    ("authorization_code"
     '(200 . "{\"access_token\":\"ya29.access-1\",\"expires_in\":3599,\"refresh_token\":\"1//refresh-1\",\"scope\":\"https://www.googleapis.com/auth/calendar\",\"token_type\":\"Bearer\"}"))
    ("refresh_token"
     '(200 . "{\"access_token\":\"ya29.access-2\",\"expires_in\":3599,\"scope\":\"https://www.googleapis.com/auth/calendar\",\"token_type\":\"Bearer\"}"))))

(defun +test-gcal--http (status json)
  "A buffer with an HTTP response: STATUS, then JSON; its headers' lines
ended by a line feed only, as url.el leaves them."
  (let ((buffer (generate-new-buffer " *http*")))
    (with-current-buffer buffer
      (insert (format "HTTP/1.1 %d Status\nContent-Type: application/json\n\n%s" status json)))
    buffer))

(defun +test-gcal--query (string)
  "STRING's query (a URL's after ?, or a request's body): an alist."
  (mapcar (lambda (pair) (cons (car pair) (cadr pair)))
          (url-parse-query-string (if (string-search "?" string)
                                      (substring string (1+ (string-search "?" string)))
                                    string))))

(defmacro +test-gcal (&rest body)
  "BODY with the stand-ins: the client's file, the keyring empty, Google
answering, no tokens this session; oauth2-auto's GPG file a temp file."
  (declare (indent 0))
  `(let ((+test-gcal--keyring nil)
         (+test-gcal--saves 0)
         (+test-gcal--token-requests nil)
         (+test-gcal--token-answer #'+test-gcal--tokens)
         (+test-gcal--calendar-answer '(200 . "{\"items\":[]}"))
         (+test-gcal--checks nil)
         (+test-browsed nil)
         (+my/calendar-client-secret (+test-gcal--client-file))
         (oauth2-auto-plstore (+test-tmp-file "gcal/oauth2-auto.plist"))
         (+my/calendar--tokens (make-hash-table :test #'equal)))
     (when (file-exists-p oauth2-auto-plstore)
       (delete-file oauth2-auto-plstore))
     (cl-letf (((symbol-function '+my/keyring-get)
                (cl-function
                 (lambda (&key host user port)
                   (should-not port)
                   (cdr (assoc (cons host user) +test-gcal--keyring)))))
               ((symbol-function '+my/keyring-save)
                (cl-function
                 (lambda (&key host user port secret)
                   (should-not port)
                   (cl-incf +test-gcal--saves)
                   (setf (alist-get (cons host user) +test-gcal--keyring nil nil #'equal) secret)
                   t)))
               ((symbol-function 'url-retrieve-synchronously)
                (lambda (url &rest _)
                  (let ((params (+test-gcal--query url-request-data)))
                    (push (cons url params) +test-gcal--token-requests)
                    (pcase-let ((`(,status . ,json) (funcall +test-gcal--token-answer params)))
                      (+test-gcal--http status json)))))
               ((symbol-function 'url-retrieve)
                (lambda (url callback &optional cbargs &rest _)
                  (push (cons url url-request-extra-headers) +test-gcal--checks)
                  (with-current-buffer
                      (if +test-gcal--calendar-answer
                          (+test-gcal--http (car +test-gcal--calendar-answer)
                                            (cdr +test-gcal--calendar-answer))
                        (generate-new-buffer " *http*"))
                    (apply callback (if +test-gcal--calendar-answer
                                        nil
                                      '(:error (error connection-failed "refused")))
                           cbargs)))))
       (+test-clear-messages)
       ,@body)))

(defun +test-gcal--redirect (port path)
  "The browser's request to oauth2-auto's listener on PORT for PATH, as
Google's redirect makes it: the page it answered."
  (let* ((buffer (generate-new-buffer " *browser*"))
         (process (make-network-process :name "browser" :buffer buffer
                                        :host "127.0.0.1" :service port)))
    (process-send-string process (format "GET %s HTTP/1.1\r\nHost: localhost:%d\r\n\r\n" path port))
    (+test-wait-for (lambda () (not (process-live-p process))) 5)
    (prog1 (with-current-buffer buffer (buffer-string))
      (delete-process process)
      (kill-buffer buffer))))

(defun +test-gcal--sign-in (address &optional answer)
  "M-x +my/calendar-sign-in for ADDRESS, the browser sent to Google's page
then back, with ANSWER (a query string; default: a code and the page's
state): the page's query, an alist."
  (+my/calendar-sign-in address)
  (let* ((query (+test-gcal--query (car +test-browsed)))
         (port (url-port (url-generic-parse-url (alist-get "redirect_uri" query nil nil #'equal)))))
    (+test-gcal--redirect port (concat "/?" (or answer
                                                (format "state=%s&code=4/the-code&scope=calendar"
                                                        (alist-get "state" query nil nil #'equal)))))
    query))

(defun +test-gcal--said (regexp)
  "Wait until *Messages* has REGEXP: non-nil if it did."
  (+test-wait-for (lambda () (> (+test-messages regexp) 0)) 5))

(defun +test-gcal--messages ()
  (with-current-buffer (messages-buffer) (buffer-string)))

;; ====== SIGNING IN ======

(ert-deftest calendar-google/sign-in ()
  "Google's page opened with your client (its secret never in the URL), the
calendar's scope and the address; its code exchanged for tokens; the
refresh token in the keyring by the address, no file written; Google
Calendar asked with the access token: signed in."
  (+test-gcal
    (let ((query (+test-gcal--sign-in "Me@Example.com")))
      (should (string-prefix-p "https://accounts.google.com/o/oauth2/auth?" (car +test-browsed)))
      (should-not (string-search +test-gcal--client-secret (car +test-browsed)))
      (dolist (expected `(("client_id" . ,+test-gcal--client-id)
                          ("scope" . "https://www.googleapis.com/auth/calendar")
                          ("login_hint" . "me@example.com")
                          ("prompt" . "consent")
                          ("access_type" . "offline")
                          ("response_type" . "code")
                          ("code_challenge_method" . "S256")))
        (should (equal (alist-get (car expected) query nil nil #'equal) (cdr expected))))
      (should (string-match-p "\\`http://localhost:[0-9]+/\\'" (alist-get "redirect_uri" query nil nil #'equal)))
      (should (+test-gcal--said "Calendar: Me@Example.com signed in$"))
      (should (= (length +test-gcal--token-requests) 1))
      (pcase-let ((`(,url . ,params) (car +test-gcal--token-requests)))
        (should (equal url "https://oauth2.googleapis.com/token"))
        (dolist (expected `(("grant_type" . "authorization_code")
                            ("code" . "4/the-code")
                            ("client_id" . ,+test-gcal--client-id)
                            ("client_secret" . ,+test-gcal--client-secret)))
          (should (equal (alist-get (car expected) params nil nil #'equal) (cdr expected))))
        (should (alist-get "code_verifier" params nil nil #'equal)))
      (should (equal +test-gcal--keyring '((("calendar.google.com" . "me@example.com") . "1//refresh-1"))))
      (should-not (file-exists-p oauth2-auto-plstore))
      (pcase-let ((`(,url . ,headers) (car +test-gcal--checks)))
        (should (string-prefix-p "https://www.googleapis.com/calendar/v3/" url))
        (should (equal (cdr (assoc "Authorization" headers)) "Bearer ya29.access-1"))))))

(ert-deftest calendar-google/sign-in-again ()
  "Signed in again (its sign-in expired, or was revoked): Google's page
opened again, its new refresh token replacing the old in the keyring."
  (+test-gcal
    (setq +test-gcal--keyring '((("calendar.google.com" . "me@example.com") . "1//old")))
    (+test-gcal--sign-in "me@example.com")
    (should (+test-gcal--said "Calendar: me@example.com signed in$"))
    (should (= (length +test-browsed) 1))
    (should (equal +test-gcal--keyring '((("calendar.google.com" . "me@example.com") . "1//refresh-1"))))))

(ert-deftest calendar-google/addresses-offered ()
  "The command asks for an address, the email's accounts offered."
  (let (offered)
    (cl-letf (((symbol-function '+my/email-accounts)
               (lambda () '((:name "work" :address "me@work.example") (:name "home" :address "me@home.example"))))
              ((symbol-function 'completing-read)
               (lambda (_prompt collection &rest _) (setq offered collection) "me@home.example")))
      (should (equal (advice-eval-interactive-spec (cadr (interactive-form '+my/calendar-sign-in)))
                     '("me@home.example")))
      (should (equal offered '("me@work.example" "me@home.example"))))))

(ert-deftest calendar-google/refused ()
  "Google refusing the client (or its code): not signed in, said, Google's
error only: never the client's secret, the code or a token; nothing kept."
  (+test-gcal
    (setq +test-gcal--token-answer
          (lambda (_) '(401 . "{\"error\":\"invalid_client\",\"error_description\":\"Unauthorized\"}")))
    (+test-gcal--sign-in "me@example.com")
    (should (+test-gcal--said "Calendar: me@example.com not signed in: Google refused it (invalid_client: Unauthorized)"))
    (should-not (string-search +test-gcal--client-secret (+test-gcal--messages)))
    (should-not (string-search "4/the-code" (+test-gcal--messages)))
    (should-not +test-gcal--keyring)
    (should-not +test-gcal--checks)))

(ert-deftest calendar-google/denied-in-the-browser ()
  "Google's page answered no (access denied): not signed in, said."
  (+test-gcal
    (+test-gcal--sign-in "me@example.com" "error=access_denied&error_description=denied")
    (should (+test-gcal--said "Calendar: me@example.com not signed in: .*access_denied"))
    (should-not +test-gcal--token-requests)
    (should-not +test-gcal--keyring)))

;; ====== THE CLIENT ======

(ert-deftest calendar-google/client-needed ()
  "No client's file, or not one: a user error saying so, Google's page not
opened."
  (+test-gcal
    (let ((+my/calendar-client-secret (+test-tmp-file "gcal/none.json")))
      (should-error (+my/calendar-sign-in "me@example.com") :type 'user-error))
    (let ((+my/calendar-client-secret (+test-gcal--client-file "{\"installed\":{\"client_id\":\"x\"}}")))
      (should-error (+my/calendar-sign-in "me@example.com") :type 'user-error))
    (let ((+my/calendar-client-secret (+test-gcal--client-file "not JSON")))
      (should-error (+my/calendar-sign-in "me@example.com") :type 'user-error))
    (should-error (+my/calendar-sign-in "not an address") :type 'user-error)
    (should-not +test-browsed)))

(ert-deftest calendar-google/client-the-emails ()
  "No client of the calendar's own: the email's."
  (+test-gcal
    (let ((+my/email-client-secret +my/calendar-client-secret)
          (+my/calendar-client-secret nil))
      (should (equal (+my/calendar--client-file) +my/email-client-secret))
      (+my/calendar-sign-in "me@example.com")
      (should (string-search (url-hexify-string +test-gcal--client-id) (car +test-browsed))))))

;; ====== STAYING SIGNED IN ======

(ert-deftest calendar-google/token-from-the-keyring ()
  "org-gcal's token (oauth2-auto's): an access token got with the refresh
token in the keyring, then kept for the session; the keyring not written
again (its token the same)."
  (+test-gcal
    (setq +test-gcal--keyring '((("calendar.google.com" . "me@example.com") . "1//kept")))
    (should (equal (aio-wait-for (oauth2-auto-access-token "Me@Example.com" 'org-gcal)) "ya29.access-2"))
    (pcase-let ((`(,_ . ,params) (car +test-gcal--token-requests)))
      (should (equal (alist-get "grant_type" params nil nil #'equal) "refresh_token"))
      (should (equal (alist-get "refresh_token" params nil nil #'equal) "1//kept"))
      (should (equal (alist-get "client_secret" params nil nil #'equal) +test-gcal--client-secret)))
    (should (equal (aio-wait-for (oauth2-auto-access-token "me@example.com" 'org-gcal)) "ya29.access-2"))
    (should (= (length +test-gcal--token-requests) 1))
    (should (= +test-gcal--saves 0))
    (should-not +test-browsed)
    (should-not (file-exists-p oauth2-auto-plstore))))

(ert-deftest calendar-google/not-signed-in ()
  "An account never signed in: an error saying to sign it in, Google's page
not opened by itself."
  (+test-gcal
    (let ((err (should-error (aio-wait-for (oauth2-auto-access-token "me@example.com" 'org-gcal)))))
      (should (string-match-p "me@example.com isn.t signed in.*M-x \\+my/calendar-sign-in"
                              (error-message-string err))))
    (should-not +test-browsed)
    (should-not +test-gcal--token-requests)))

(ert-deftest calendar-google/expired ()
  "Its refresh token refused (expired, revoked): an error saying to sign in
again, without the client's secret or the token; Google's page not opened."
  (+test-gcal
    (setq +test-gcal--keyring '((("calendar.google.com" . "me@example.com") . "1//revoked"))
          +test-gcal--token-answer
          (lambda (_) '(400 . "{\"error\":\"invalid_grant\",\"error_description\":\"Token has been expired or revoked.\"}")))
    (let* ((err (should-error (aio-wait-for (oauth2-auto-access-token "me@example.com" 'org-gcal))))
           (text (error-message-string err)))
      (should (string-match-p "sign-in expired: M-x \\+my/calendar-sign-in" text))
      (should-not (string-search +test-gcal--client-secret text))
      (should-not (string-search "1//revoked" text)))
    (should-not +test-browsed)))

(ert-deftest calendar-google/other-providers-their-own ()
  "oauth2-auto's other providers: its own data, not the calendar's client."
  (+test-gcal
    (let ((oauth2-auto-google-client-id "theirs")
          (oauth2-auto-google-client-secret "their-secret"))
      (should (equal (alist-get 'client_id (oauth2-auto--provider-info 'google)) "theirs")))
    (should (equal (alist-get 'client_id (oauth2-auto--provider-info 'org-gcal)) +test-gcal--client-id))))

;; ====== THE CHECK ======

(ert-deftest calendar-google/check-says-what-is-missing ()
  "Signed in but Google Calendar refusing: why said, what to do (the API
off in your project; the calendar's permission not given); not reached:
said."
  (+test-gcal
    (dolist (case '(("{\"error\":{\"code\":403,\"message\":\"Google Calendar API has not been used in project 1 before or it is disabled.\",\"errors\":[{\"reason\":\"accessNotConfigured\"}],\"status\":\"PERMISSION_DENIED\",\"details\":[{\"@type\":\"type.googleapis.com/google.rpc.ErrorInfo\",\"reason\":\"SERVICE_DISABLED\"}]}}"
                     . "signed in, but the Google Calendar API is off in your Google Cloud project: turn it on")
                    ("{\"error\":{\"code\":403,\"message\":\"Request had insufficient authentication scopes.\",\"errors\":[{\"reason\":\"insufficientPermissions\"}],\"status\":\"PERMISSION_DENIED\",\"details\":[{\"@type\":\"type.googleapis.com/google.rpc.ErrorInfo\",\"reason\":\"ACCESS_TOKEN_SCOPE_INSUFFICIENT\"}]}}"
                     . "signed in without Google Calendar's permission: allow it")
                    ("{\"error\":{\"code\":403,\"message\":\"Something else.\"}}"
                     . "signed in, but Google Calendar refused it (403: Something else.)")))
      (let ((+test-gcal--calendar-answer (cons 403 (car case))))
        (+my/calendar--check "me@example.com" "ya29.token")
        (should (+test-gcal--said (regexp-quote (concat "Calendar: me@example.com " (cdr case)))))))
    (let ((+test-gcal--calendar-answer nil))
      (+my/calendar--check "me@example.com" "ya29.token")
      (should (+test-gcal--said "Calendar: me@example.com signed in; Google Calendar not reached")))))
