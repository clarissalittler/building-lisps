(in-package #:building-lisps)

(defun show-offers ()
  (format t "~&Restarts~%")
  (dolist (item *guest-restarts*)
    (let ((fn (offer-function item)))
      (format t "  ~S~%" (cons (offer-name item)
                               (when (procedure-p fn)
                                 (parameters-required (procedure-parameters fn))))))))

(defun check-debug-request (command)
  (unless (and (consp command) (list-length command))
    (error "Use (restart-name arguments...)"))
  (let* ((item (or (guest-find-restart (car command)) (error "Unknown restart")))
         (fn (offer-function item)))
    (when (procedure-p fn)
      (let* ((params (procedure-parameters fn))
             (min (length (parameters-required params)))
             (n (length (cdr command))))
        (unless (and (<= min n)
                     (or (parameters-rest params) (<= n (+ min (length (parameters-optional params))))))
          (error "Wrong argument count"))))
    item))

(defun read-command (line)
  (multiple-value-bind (command cursor present) (read-next line 0 nil t)
    (unless (and present (not (nth-value 2 (read-next line cursor nil t))))
      (error "Expected one command"))
    (or (find command '(:where :bindings :restarts :quit)
              :key (lambda (name) (read-one (symbol-name name))))
        (progn (check-debug-request command) command))))

(defun debug-notice (object)
  (let ((*package* (find-package :building-lisps.names))
        (*print-pretty* nil) (*print-circle* t))
    (format t "~&Stopped at ~A~%Commands  where  bindings  restarts  quit~%" object)
    (show-offers)
    (loop
      (write-string "debug> ")
      (finish-output)
      (let ((line (read-line *standard-input* nil)))
        (unless line (error "End of debugger input"))
        ;; Catch command errors only. A valid restart can transfer control,
        ;; signal again or return to the debugger.
        (let ((command (handler-case (read-command line)
                         (error (e) (format t "~&~A~%" e) nil))))
          (case command
            ((nil))
            (:where (loop for call in *guest-calls* for i from 0 do
                     (format t "~&  ~D  ~S~%" i call)))
            (:bindings (dolist (cell *dynamic*) (format t "~&  ~S = ~S~%" (car cell) (cdr cell))))
            (:restarts (show-offers))
            (:quit (error "Left guest debugger"))
            (otherwise
             (show-results (multiple-value-list (apply #'guest-invoke-restart command))))))))))

(defun debug-repl (&optional path)
  (let ((*guest-debugger* #'debug-notice) (session (new-session)))
    (when path (run-file path session))
    (repl session)))

(export '(debug-repl))
