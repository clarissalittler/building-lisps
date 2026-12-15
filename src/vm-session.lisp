(in-package #:building-lisps)

(defstruct (vm-session (:include session)))
(declaim (ftype function vm-file))

(defun new-vm-session (&key (library t))
  (let* ((builtins (list (cons 'eql #'eql) (cons 'append #'append)
                         (cons 'funcall :funcall) (cons 'apply :apply)
                         (cons 'macroexpand-1 :expand)
                         (cons 'gensym #'gensym) (cons 'values #'values)))
         (session (make-vm-session :functions (append builtins (macro-functions) (primitives)))))
    (when library (vm-file *library-path* session))
    session))

(defun vm-top-level (form session &optional trace-output)
  ;; Make earlier top-level definitions available to later compilations.
  (if (and (consp form) (eq (car form) 'progn) (cdr form))
      (let ((results nil))
        (dolist (part (cdr form) (values-list results))
          (setf results (multiple-value-list (vm-top-level part session trace-output)))))
      (run-machine (start-machine (compile-form form session) session) trace-output)))

(defun vm-source (source &optional (session (new-vm-session)) trace-output)
  (check-type session vm-session)
  (let ((cursor 0) (results nil))
    (loop
      (multiple-value-bind (form next present) (read-in-session source cursor session)
        (unless present (return (values-list results)))
        (setf cursor next
              results (multiple-value-list (vm-top-level form session trace-output)))))))

(defun vm-file (path &optional (session (new-vm-session)))
  (with-open-file (in path)
    (vm-source (with-output-to-string (out)
                 (loop for line = (read-line in nil) while line do (write-line line out)))
               session)))

(defun compile-one (source session)
  (multiple-value-bind (form next present) (read-in-session source 0 session)
    (unless present (error "Expected a form"))
    (when (nth-value 2 (read-in-session source next session)) (error "Expected a single form"))
    (compile-form form session)))

(export '(new-vm-session vm-source vm-file compile-one listing
          start-machine vm-step machine-done machine-results describe-step run-machine))
