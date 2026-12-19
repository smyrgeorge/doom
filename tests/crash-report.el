;;; tests/crash-report.el -*- lexical-binding: t; -*-
;; The crash of a test Emacs, from macOS's crash report of it (its .ips: a
;; line of JSON, then the report's JSON), for tests/run.sh to show under the
;; file's result:
;;
;;   emacs --batch -Q -l tests/crash-report.el -f +test-crash-report-batch REPORT
;;
;;   crashed: SIGSEGV on thread 17 (CVDisplayLink)
;;     CoreVideo  CVHWTime::reset() + 48
;;     CoreVideo  CVXTime::reset() + 52
;;     ...
;;
;; The thread is the one where it crashed: Emacs's handler of a crash
;; (deliver_fatal_thread_signal, from handle_sigsegv for a SIGSEGV) runs
;; there and sends the signal on to the main thread, which aborts; the
;; report's triggered thread is then the main one, idle (doom-yg4p). Its
;; frames are those below the handler, where the signal came. Without that
;; handler in any thread: the triggered thread's top frames.

(require 'cl-lib)

(defconst +test-crash-report-frames 8
  "How many frames of the crashed thread `+test-crash-report' shows.")

(defun +test-crash-report--read (file)
  "The crash report FILE (.ips) as an alist: its JSON after its first line."
  (with-temp-buffer
    (insert-file-contents file)
    (goto-char (point-min))
    (forward-line 1)
    (json-parse-buffer :object-type 'alist :array-type 'list :null-object nil :false-object nil)))

(defun +test-crash-report--symbols (thread)
  "The symbols of THREAD's frames, innermost first (nil: one without)."
  (mapcar (lambda (frame) (alist-get 'symbol frame)) (alist-get 'frames thread)))

(defun +test-crash-report--frame (frame images)
  "FRAME as a line: its image's name (IMAGES, the report's), its symbol and
offset in it, or its offset in the image if it has no symbol."
  (let ((image (and (natnump (alist-get 'imageIndex frame))
                    (alist-get 'name (nth (alist-get 'imageIndex frame) images))))
        (symbol (alist-get 'symbol frame))
        (at (alist-get 'symbolLocation frame)))
    (format "  %s  %s" (or image "???")
            (cond ((and symbol at) (format "%s + %s" symbol at))
                  (symbol)
                  (t (format "0x%x" (or (alist-get 'imageOffset frame) 0)))))))

(defun +test-crash-report (file)
  "What the crash report FILE (macOS's .ips) says crashed, as text: a line
naming the signal and the thread (its number, its name or queue), then its
top frames (`+test-crash-report-frames'), a line each: those below Emacs's
handler in the thread it ran in, else the triggered thread's."
  (let* ((report (+test-crash-report--read file))
         (images (alist-get 'usedImages report))
         (threads (alist-get 'threads report))
         (at (cl-position-if (lambda (thread)
                               (member "deliver_fatal_thread_signal" (+test-crash-report--symbols thread)))
                             threads))
         frames)
    (if at
        (let* ((names (+test-crash-report--symbols (nth at threads)))
               (handler (cl-position "deliver_fatal_thread_signal" names :test #'equal))
               (tramp (cl-position "_sigtramp" names :test #'equal :start handler)))
          (setq frames (nthcdr (1+ (or tramp handler)) (alist-get 'frames (nth at threads)))))
      (setq at (or (cl-position-if (lambda (thread) (alist-get 'triggered thread)) threads) 0)
            frames (alist-get 'frames (nth at threads))))
    (let* ((thread (nth at threads))
           (exception (alist-get 'exception report))
           (signal (cond ((member "handle_sigsegv" (+test-crash-report--symbols thread)) "SIGSEGV")
                         ((alist-get 'type exception)
                          (concat (alist-get 'type exception)
                                  (and (alist-get 'signal exception)
                                       (format " (%s)" (alist-get 'signal exception)))))
                         ("a signal")))
           (name (or (alist-get 'name thread) (alist-get 'queue thread))))
      (mapconcat #'identity
                 (cons (format "crashed: %s on thread %d%s" signal at (if name (format " (%s)" name) ""))
                       (mapcar (lambda (frame) (+test-crash-report--frame frame images))
                               (seq-take frames +test-crash-report-frames)))
                 "\n"))))

(defun +test-crash-report-batch ()
  "`+test-crash-report' of the file named next on the command line, printed.
Exits 1 if it can't be read (not there, not whole yet)."
  (let ((file (pop command-line-args-left)))
    (condition-case err
        (princ (concat (+test-crash-report file) "\n"))
      (error (message "crash-report.el: %s: %s" file (error-message-string err))
             (kill-emacs 1)))))

;;; crash-report.el ends here
