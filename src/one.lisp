(in-package #:building-lisps)

(defstruct (closure (:constructor close-over (params body vars &optional funcs)))
  params body vars funcs)

;; A recursive function can reach itself through its environment.
(defmethod print-object ((object closure) stream)
  (print-unreadable-object (object stream :type t)
    (format stream "~S" (closure-params object))))

(defun lisp-1 (form &optional (env (primitives)))
  (flet ((ev (part) (lisp-1 part env)))
    (cond ((literal-p form) form)
          ((symbolp form) (lookup form env))
          (t
           (destructuring-bind (op &rest args) form
             (case op
               (quote (destructuring-bind (x) args x))
               (if (destructuring-bind (test yes &optional no) args
                     (if (ev test) (ev yes) (ev no))))
               (let (destructuring-bind (specs &rest body) args
                      (let ((inner (let-env specs #'ev env)))
                        (sequence-value body (lambda (x) (lisp-1 x inner))))))
               (progn (sequence-value args #'ev))
               (setq (destructuring-bind (name rhs) args
                       (setf (cdr (binding name env)) (ev rhs))))
               (lambda (destructuring-bind (params &rest body) args
                         (close-over params body env)))
               (otherwise
                (let ((fn (ev op))
                      (values (mapcar #'ev args)))
                  (etypecase fn
                    (function (apply fn values))
                    (closure
                     (let ((inner (extend (closure-params fn) values
                                          (closure-vars fn))))
                       (sequence-value (closure-body fn)
                                       (lambda (x) (lisp-1 x inner))))))))))))))
