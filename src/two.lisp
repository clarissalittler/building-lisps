(in-package #:building-lisps)

(defun function-value (designator vars funcs)
  (cond ((symbolp designator) (lookup designator funcs))
        ((and (consp designator) (eq (car designator) 'lambda))
         (destructuring-bind (lambda params &rest body) designator
           (declare (ignore lambda))
           (close-over params body vars funcs)))
        (t (error "Invalid function name or lambda expression ~S" designator))))

(defun local-functions (definitions vars funcs recursive-p)
  (let* ((names (mapcar #'first definitions))
         (slots (make-list (length names)))
         (inner (extend names slots funcs)))
    (dolist (definition definitions inner)
      (destructuring-bind (name params &rest body) definition
        (setf (cdr (binding name inner))
              (close-over params body vars (if recursive-p inner funcs)))))))

(defun lisp-2 (program)
  (let ((globals (primitives)))
    (labels
        ((invoke (fn &rest values)
           ;; A symbol passed to FUNCALL designates a global function.
           (etypecase fn
             (symbol (apply #'invoke (lookup fn globals) values))
             (function (apply fn values))
             (closure
              (let ((inner (extend (closure-params fn) values (closure-vars fn))))
                (body-value (closure-body fn) inner (closure-funcs fn))))))
         (body-value (body vars funcs)
           (sequence-value body (lambda (x) (evaluate x vars funcs))))
         (evaluate (form vars funcs)
           (flet ((ev (part) (evaluate part vars funcs)))
             (cond ((literal-p form) form)
                   ((symbolp form) (lookup form vars))
                   (t
                    (destructuring-bind (op &rest args) form
                      (case op
                        (quote (destructuring-bind (x) args x))
                        (if (destructuring-bind (test yes &optional no) args
                              (if (ev test) (ev yes) (ev no))))
                        (let (destructuring-bind (specs &rest body) args
                               (body-value body (let-env specs #'ev vars) funcs)))
                        (progn (body-value args vars funcs))
                        (setq (destructuring-bind (name rhs) args
                                (setf (cdr (binding name vars)) (ev rhs))))
                        (function (destructuring-bind (name) args
                                    (function-value name vars funcs)))
                        (lambda (function-value form vars funcs))
                        ((flet labels)
                         (destructuring-bind (defs &rest body) args
                           (let ((inner (local-functions defs vars funcs
                                                         (eq op 'labels))))
                             (body-value body vars inner))))
                        (otherwise
                         (let ((fn (function-value op vars funcs)))
                           (apply #'invoke fn (mapcar #'ev args)))))))))))
      (push (cons 'funcall #'invoke) globals)
      (evaluate program nil globals))))
