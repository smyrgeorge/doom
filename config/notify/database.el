;;; $DOOMDIR/config/notify/database.el -*- lexical-binding: t; -*-
;; Notifications of the database client (config/database.el): a slow query
;; done. Loaded from config/notify.el.

;; THE KIND (see config/notify.el)
(+my/notify-define 'database-query-done "Database" "A slow query is done (its rows, or its error)")

(defvar +my/notify-database-seconds 10
  "A query taking this long or longer is said once it's done (Emacs not
in front).")

(defun +my/notify-database--done (source result)
  "SOURCE's run done with RESULT (`+my/database-run-done-functions'): said
if it took `+my/notify-database-seconds' or more, but cancelled; a click
showing SOURCE."
  (when (and (>= (or (plist-get result :seconds) 0) +my/notify-database-seconds)
             (not (plist-get result :cancelled)))
    (let ((name (plist-get result :connection))
          (took (+my/database-duration (plist-get result :seconds))))
      (+my/notify 'database-query-done
                  (if (plist-get result :error)
                      (format "Query on %s failed after %s: %s" name took
                              (car (split-string (plist-get result :error) "\n")))
                    (let* ((table (+my/database--table result))
                           (total (plist-get table :total)))
                      (format "Query on %s done: %s in %s" name
                              (if total (format "%d row%s" total (if (= total 1) "" "s"))
                                (or (caar (plist-get table :rows)) "done"))
                              took)))
                  :buffer source))))

(add-hook '+my/database-run-done-functions #'+my/notify-database--done)
