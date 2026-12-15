(in-package #:building-lisps)

;; Part X generalizes the old notice layout and slot readers. Conditions
;; now share the class table and generic reader machinery with DEFCLASS.
(defun notice-p (object)
  (and (guest-instance-p object) (guest-typep object 'condition)))

(defun make-notice (name &rest arguments)
  (let ((class (find-guest-class name nil)))
    (unless (and class (subclass-p class (find-guest-class 'condition)))
      (error "Unknown condition ~S" name))
    (initialize-fields (allocate-guest class) arguments)))

(defun eval-handler-bind (args scope)
  (destructuring-bind (bindings &rest body) args
    (let* ((group (loop for (type expression) in bindings
                        collect (cons type (interpret expression scope))))
           (*guest-handlers* (cons group *guest-handlers*)))
      (eval-body body scope))))

(defun notify-guest (object)
  ;; A nested signal sees only groups outside the one being tried.
  (loop for (group . outer) on *guest-handlers* do
    (dolist (entry group)
      (when (guest-typep object (car entry))
        (let ((*guest-handlers* outer))
          (invoke (cdr entry) object)))))
  nil)

(defun as-notice (datum arguments)
  (if (notice-p datum)
      (if arguments (error "Extra condition arguments") datum)
      (apply #'make-notice datum arguments)))

(defun guest-signal (datum &rest arguments)
  (notify-guest (as-notice datum arguments)))

(defun guest-error (datum &rest arguments)
  (let ((object (as-notice datum arguments)))
    (notify-guest object)
    (when *guest-debugger* (funcall *guest-debugger* object))
    (error "Unhandled guest condition ~A" object)))

;; A normal return bypasses the deferred work. A transfer delivers a
;; thunk to run only once the protected dynamic extent has ended.
(defun call-case (body)
  (let ((key (gensym)))
    (funcall (catch key (return-from call-case (funcall body key))))))

(defun deferred-handler (key clause scope)
  (destructuring-bind (type variables &rest forms) clause
    (when (cdr variables) (error "At most one condition variable"))
    (cons type (lambda (object)
                 (throw key (lambda () (bind-results variables (list object) forms scope)))))))

(defun eval-handler-case (args scope)
  (destructuring-bind (expression &rest clauses) args
    (let ((normal (assoc :no-error clauses)))
      (call-case
       (lambda (key)
         (let* ((group (loop for clause in clauses unless (eq clause normal)
                             collect (deferred-handler key clause scope)))
                (results (let ((*guest-handlers* (cons group *guest-handlers*)))
                           (multiple-value-list (interpret expression scope)))))
           (if normal
               (call-procedure (make-guest-function nil (second normal) (cddr normal) scope)
                               results)
               (values-list results))))))))
