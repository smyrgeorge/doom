;;; tests/unit/test-github-retry.el -*- lexical-binding: t; -*-
;; tests/github/retry.sh, which runs the installers in GitHub's tests: a
;; command that fails as a host is down is run again, any other failure isn't
;; (doom-h81e). With a fake command, which says what it's told each time.

(defun +test-github-retry--run (pauses &rest tries)
  "retry.sh with PAUSES (RETRY_PAUSES) and a command that does TRIES in turn.
Each (STATUS . TEXT), what it exits with and prints; the last again after.
Return (STATUS RUNS OUTPUT), RUNS how many times the command ran."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "retry-") t)))
         (default-directory dir)
         (process-environment (append (list (concat "RETRY_PAUSES=" pauses) (concat "TMPDIR=" dir)) process-environment)))
    (cl-loop for (status . text) in tries
             for n from 1
             do (write-region (format "cat <<'TEXT' >&2\n%s\nTEXT\nexit %d\n" text status) nil (format "try-%d" n) nil 'silent))
    (write-region (format "#!/bin/sh
echo run >>runs
n=$(wc -l <runs); [ $n -le %d ] || n=%d
. ./try-$((n))
" (length tries) (length tries)) nil "command" nil 'silent)
    (set-file-modes "command" #o755)
    (with-temp-buffer
      (let ((status (call-process "bash" nil t nil (expand-file-name "tests/github/retry.sh" +test-root) "./command" "an argument")))
        (list status
              (with-temp-buffer (insert-file-contents (concat dir "runs")) (count-lines (point-min) (point-max)))
              (buffer-string))))))

(defconst +test-github-retry--504
  "fatal: unable to access 'https://codeberg.org/a/b.git/': The requested URL returned error: 504"
  "What git said as Codeberg was down.")

(ert-deftest github-retry/a-host-down-for-a-while ()
  "Run again till the host answers; said, with why."
  (pcase-let ((`(,status ,runs ,output)
               (+test-github-retry--run "0 0 0" (cons 255 +test-github-retry--504)
                                        (cons 255 "error: RPC failed; curl 92 HTTP/2 stream 5 was not closed cleanly")
                                        (cons 0 "synced"))))
    (should (equal (list status runs) '(0 3)))
    (should (string-search "a host is down (The requested URL returned error: 504): ./command run again in 0 s" output))
    (should (string-search "synced" output))))

(ert-deftest github-retry/another-failure ()
  "Not a host's: once, its status kept. A package that's gone (404) too."
  (dolist (text '("Symbol's value as variable is void: foo" "The requested URL returned error: 404"))
    (should (equal (seq-take (+test-github-retry--run "0 0" (cons 3 text)) 2) '(3 1)))))

(ert-deftest github-retry/a-host-that-stays-down ()
  "As many tries as pauses, and the first; then it fails, with its status."
  (pcase-let ((`(,status ,runs ,output) (+test-github-retry--run "0 0" (cons 255 +test-github-retry--504))))
    (should (equal (list status runs) '(255 3)))
    (should (string-search "a host is still down" output))))

(ert-deftest github-retry/one-that-works ()
  "Run once, whatever it printed of a host."
  (should (equal (seq-take (+test-github-retry--run "0" (cons 0 +test-github-retry--504)) 2) '(0 1))))

(ert-deftest github-retry/its-questions-answered-again ()
  "Run again, what it asks is answered y; the first time, nothing is."
  (let ((asks "TEXT\nif read -r answer; then echo \"told $answer\"; else echo 'told nothing'; fi\ncat <<'TEXT'\n"))
    (pcase-let ((`(,status ,runs ,output)
                 (+test-github-retry--run "0" (cons 255 (concat +test-github-retry--504 "\n" asks)) (cons 0 asks))))
      (should (equal (list status runs) '(0 2)))
      (should (string-match-p "told nothing\\(.\\|\n\\)*told y" output)))))
