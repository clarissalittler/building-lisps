(in-package #:building-lisps)

(defun calculate (form &optional env)
  (flet ((ev (part) (calculate part env)))
    (cond ((literal-p form) form)
          ((symbolp form) (lookup form env))
          (t
           (destructuring-bind (op &rest args) form
             (case op
               (quote (destructuring-bind (x) args x))
               (if (destructuring-bind (test yes &optional no) args
                     (if (ev test) (ev yes) (ev no))))
               (let (destructuring-bind (specs body) args
                      (calculate body (let-env specs #'ev env))))
               (otherwise
                (apply (lookup op (primitives)) (mapcar #'ev args)))))))))
