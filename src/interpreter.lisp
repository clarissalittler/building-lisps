(in-package #:building-lisps)

(defun install-definition (name params body scope)
  (variable-name name)
  (let ((fn (make-guest-function name params body scope)))
    ;; One operator binding per name, whether it's a macro or a function.
    (setf (session-functions *session*)
          (acons name fn (remove name (session-functions *session*) :key #'car))
          (session-macros *session*) (remove name (session-macros *session*) :key #'car)))
  name)

(defun resolve-function (op scope)
  (cond ((symbolp op)
         (cdr (or (assoc op (scope-funcs scope))
                  (binding op (session-functions *session*)))))
        ((and (consp op) (eq (car op) 'lambda))
         (destructuring-bind (params &rest body) (cdr op)
           (make-guest-function nil params body scope)))
        (t (error "Invalid operator ~S" op))))

(defun eval-local-functions (defs body scope recursive)
  (let* ((inner (copy-scope scope))
         (names (mapcar #'car defs)))
    (setf (scope-funcs inner)
          (extend names (make-list (length names)) (scope-funcs scope)))
    (dolist (def defs)
      (destructuring-bind (name params &rest forms) def
        (setf (cdr (binding name (scope-funcs inner)))
              (make-guest-function name params forms (if recursive inner scope)))))
    (multiple-value-bind (forms specials) (declarations body)
      (eval-body forms (declared-scope inner specials)))))

(defun eval-body (forms scope)
  (loop while (cdr forms) do (interpret (pop forms) scope))
  (if forms (interpret (car forms) scope) nil))

(defun bind-results (names results body scope)
  (let ((*dynamic* *dynamic*))
    (multiple-value-bind (forms specials) (declarations body)
      (dolist (name names)
        (setf scope (bind-variable name (pop results) scope specials)))
      (eval-body forms (declared-scope scope specials)))))

(defun eval-block (name body scope)
  (let ((key (gensym)) (child (copy-scope scope)))
    (push (cons name key) (scope-blocks child))
    (catch key (eval-body body child))))

(defun eval-catch (tag body scope)
  (let* ((key (gensym)) (*catches* (acons tag key *catches*)))
    (catch key (eval-body body scope))))

(declaim (ftype function define-guest-class define-generic define-method
               eval-handler-bind eval-handler-case
               eval-restart-bind eval-restart-case))

(defun interpret (form scope)
  (flet ((ev (x) (interpret x scope)))
    (cond
      ((or (literal-p form) (keywordp form) (characterp form)) form)
      ((symbolp form)
       (let ((alias (symbol-rewrite form scope)))
         (if alias (ev (symbol-template-form alias)) (variable-value form scope))))
      (t
       (destructuring-bind (op &rest args) form
         (case op
           ((defpackage in-package) (package-directive op args *session*))
           (quote (destructuring-bind (x) args x))
           (if (destructuring-bind (test yes &optional no) args
                 (if (ev test) (ev yes) (ev no))))
           (progn (eval-body args scope))
           ((let let*) (destructuring-bind (specs &rest body) args
                         (eval-let specs body scope (eq op 'let*))))
           (setq (eval-assignments args scope))
           (function (destructuring-bind (name) args (resolve-function name scope)))
           (lambda (resolve-function form scope))
           ((flet labels)
            (destructuring-bind (defs &rest body) args
              (eval-local-functions defs body scope (eq op 'labels))))
           (defun
            (destructuring-bind (name params &rest body) args
              (install-definition name params body scope)))
           ((defmacro define-compiler-macro define-setf-expander)
            (define-transformer op args scope))
           ((macrolet symbol-macrolet)
            (eval-body (cdr args) (local-syntax op (car args) scope)))
           (eval-when (when (member :execute (car args)) (eval-body (cdr args) scope)))
           ((defclass define-condition)
            (destructuring-bind (name parents slots) args
              (define-guest-class name parents slots scope (eq op 'define-condition))))
           (defgeneric (apply #'define-generic args))
           (defmethod (define-method args scope))
           ((setf incf) (ev (expand-assignment op args scope)))
           (handler-bind (eval-handler-bind args scope))
           (handler-case (eval-handler-case args scope))
           (restart-bind (eval-restart-bind args scope))
           (restart-case (eval-restart-case args scope))
           (defvar (destructuring-bind (name &optional (init nil supplied)) args
                     (define-special name init supplied nil scope)))
           (defparameter (destructuring-bind (name init) args
                           (define-special name init t t scope)))
           (multiple-value-list
            (destructuring-bind (x) args (multiple-value-list (ev x))))
           (multiple-value-bind
            (destructuring-bind (names x &rest body) args
              (bind-results names (multiple-value-list (ev x)) body scope)))
           (block (destructuring-bind (name &rest body) args
                    (eval-block name body scope)))
           (return-from
            (destructuring-bind (name &optional result) args
              (throw (lookup name (scope-blocks scope)) (ev result))))
           (catch (destructuring-bind (tag &rest body) args
                    (eval-catch (ev tag) body scope)))
           (throw (destructuring-bind (tag result) args
                    (let* ((value (ev tag)) (results (multiple-value-list (ev result))))
                      (let ((entry (assoc value *catches* :test #'eq)))
                        (unless entry (error "Unbound catch tag ~S" value))
                        (throw (cdr entry) (values-list results))))))
           (unwind-protect
            (destructuring-bind (protected &rest cleanup) args
              (unwind-protect (ev protected) (eval-body cleanup scope))))
           (otherwise
            (multiple-value-bind (expanded changed) (expand-once form scope)
              (if changed
                  (ev expanded)
                  (apply #'invoke (resolve-function op scope) (mapcar #'ev args)))))))))))
