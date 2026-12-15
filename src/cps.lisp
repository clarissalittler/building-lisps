(in-package #:building-lisps)

;; Bounce only on tagged requests. A procedure can itself be the final value.
(defstruct (request (:constructor later (fn &rest args))) fn args)

(defun trampoline (answer)
  (loop while (request-p answer) do
    (setf answer (apply (request-fn answer) (request-args answer))))
  answer)

;; The shared syntax and primitive bindings for the two new Lisp-1s.
(defun let-call (specs body)
  (dolist (spec specs)
    (unless (and (consp spec) (= 2 (length spec)))
      (error "Expected (name init), got ~S" spec)))
  (cons (list* 'lambda (mapcar #'first specs) body) (mapcar #'second specs)))

(defun control-env (&optional wind)
  (let ((env (acons (read-one "call/cc") :call/cc (primitives))))
    (if wind (acons (read-one "dynamic-wind") :dynamic-wind env) env)))

(defstruct (saved-k (:constructor save-k (engine k &optional winds)))
  engine k winds)

(defmethod print-object ((object saved-k) stream)
  (print-unreadable-object (object stream)
    (format stream "~A continuation" (saved-k-engine object))))

(defun checked-k (saved engine)
  (unless (and (saved-k-p saved) (eq engine (saved-k-engine saved)))
    (error "Expected a ~A continuation" engine))
  (saved-k-k saved))

(defun only-argument (args)
  (unless (and args (null (cdr args))) (error "Expected exactly one argument"))
  (car args))

(declaim (ftype function cps-eval cps-invoke))

(defun cps-body (forms env k)
  (cond ((null forms) (later k nil))
        ((null (cdr forms)) (later #'cps-eval (car forms) env k))
        (t (later #'cps-eval (car forms) env
                  (lambda (ignored)
                    (declare (ignore ignored))
                    (later #'cps-body (cdr forms) env k))))))

(defun cps-args (fn remaining rev env k)
  (if remaining
      (later #'cps-eval (car remaining) env
             (lambda (v)
               (later #'cps-args fn (cdr remaining) (cons v rev) env k)))
      (later #'cps-invoke fn (reverse rev) k)))

(defun cps-eval (form env k)
  (cond
    ((literal-p form) (later k form))
    ((symbolp form) (later k (lookup form env)))
    (t
     (destructuring-bind (op &rest args) form
       (case op
         (quote (destructuring-bind (x) args (later k x)))
         (if (destructuring-bind (test yes &optional no) args
               (later #'cps-eval test env
                      (lambda (v) (later #'cps-eval (if v yes no) env k)))))
         (progn (later #'cps-body args env k))
         (let (destructuring-bind (specs &rest body) args
                (later #'cps-eval (let-call specs body) env k)))
         (setq (destructuring-bind (name rhs) args
                 (let ((cell (binding name env)))
                   (later #'cps-eval rhs env
                          (lambda (v) (setf (cdr cell) v) (later k v))))))
         (lambda (destructuring-bind (params &rest body) args
                   (later k (close-over params body env))))
         (otherwise
          (later #'cps-eval op env
                 (lambda (fn) (later #'cps-args fn args nil env k)))))))))

(defun cps-invoke (fn args k)
  (cond
    ((eq fn :call/cc)
     (later #'cps-invoke (only-argument args) (list (save-k :cps k)) k))
    ((saved-k-p fn)
     (later (checked-k fn :cps) (only-argument args)))
    ((closure-p fn)
     (later #'cps-body (closure-body fn)
            (extend (closure-params fn) args (closure-vars fn)) k))
    ((functionp fn) (later k (apply fn args)))
    (t (error "Cannot call ~S" fn))))

(defun cps (form &optional (env (control-env)))
  (trampoline (later #'cps-eval form env #'identity)))

(defun resume-cps (saved value)
  (trampoline (later (checked-k saved :cps) value)))

(export '(cps resume-cps))
