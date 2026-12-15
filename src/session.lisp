(in-package #:building-lisps)

(defparameter *library-path*
  (merge-pathnames "../lib/base.lisp" *load-truename*))

(defun top-level (form session)
  (let ((*session* session) (*dynamic* nil) (*catches* nil)
        (*guest-handlers* nil) (*guest-restarts* nil) (*guest-calls* nil))
    (interpret form (make-scope))))

(declaim (ftype function run-file))

(defun new-session (&key (library t))
  (let* ((builtins (list (cons 'eql #'eql) (cons 'append #'append)
                         (cons 'funcall #'invoke) (cons 'apply #'apply-guest)
                         (cons 'macroexpand-1 #'expand-once)
                         (cons 'gensym #'gensym) (cons 'values #'values)))
         (session (make-session :functions (append builtins (macro-functions) (object-functions)
                                                       (condition-functions) (primitives)))))
    (let ((*session* session)) (bootstrap-objects))
    (when library (run-file *library-path* session))
    session))

(defun read-in-session (source cursor session)
  (let ((*session* session)
        (*resolve-token* (lambda (token) (resolve-token token session))))
    (read-next source cursor nil t (session-readers session))))

(defun run-source (source &optional (session (new-session)))
  "Evaluate each complete form once. Return all values of the last one."
  (let ((cursor 0) (results nil))
    (loop
      (multiple-value-bind (form next present) (read-in-session source cursor session)
        (unless present (return (values-list results)))
        (setf cursor next
              results (multiple-value-list (top-level form session)))))))

(defun run-file (path &optional (session (new-session)))
  (with-open-file (in path)
    (run-source (with-output-to-string (out)
                  (loop for c = (read-char in nil) while c do (write-char c out)))
                session)))

(defun show-results (results)
  (let ((*package* (find-package :building-lisps.names)) (*print-circle* t))
    (if results
        (dolist (result results) (write-line (prin1-to-string result)))
        (write-line "; no values"))))

(defun repl (&optional (session (new-session)) (evaluate #'top-level) (prompt "cl> "))
  (let ((pending "") (problem nil))
    (loop
      (write-string (if problem "... " prompt))
      (finish-output)
      (let ((line (read-line *standard-input* nil)))
        (unless line
          (when problem (error problem))
          (return))
        (setf pending (format nil "~A~A~%" pending line) problem nil))
      (handler-case
          (loop
            (multiple-value-bind (form next present) (read-in-session pending 0 session)
              (unless present (setf pending "") (return))
              ;; Drop the complete prefix even if evaluating it fails.
              (setf pending (subseq pending next))
              (handler-case (show-results (multiple-value-list (funcall evaluate form session)))
                (error (e) (format *error-output* "~&Error: ~A~%" e)))))
        (incomplete-input (e) (setf problem e))
        (error (e) (format *error-output* "~&Error: ~A~%" e)
                   (setf pending ""))))))
