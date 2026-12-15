(in-package #:building-lisps)

;; Look up syntax in the same ribs that ordinary declarations extend.
;; A nearer ordinary binding must hide a more distant transformer.
(defun symbol-rewrite (name env)
  (let ((value (cdr (assoc name (etypecase env
                                  (null nil) (scope (scope-vars env))
                                  (layout (layout-vars env)))))))
    (and (symbol-template-p value) value)))

(defun local-operator (name env)
  (assoc name (etypecase env
                (null nil) (scope (scope-funcs env)) (layout (layout-funcs env)))))

(defun parse-transformer (params)
  ;; Convert &whole and &environment to leading required parameters.
  (let ((whole nil) (environment nil) (ordinary nil))
    (when (eq (car params) '&whole)
      (pop params)
      (setf whole (variable-name (pop params))))
    (loop while params for item = (pop params) do
      (if (eq item '&environment)
          (progn
            (when environment (error "Duplicate &environment"))
            (setf environment (variable-name (pop params))))
          (push item ordinary)))
    (values (append (when whole (list whole)) (when environment (list environment))
                    (nreverse ordinary))
            whole environment)))

(defun install-transformer (kind name entry)
  (variable-name name)
  (ecase kind
    (defmacro
     (setf (session-functions *session*) (remove name (session-functions *session*) :key #'car)
           (session-macros *session*)
           (acons name entry (remove name (session-macros *session*) :key #'car))))
    (define-compiler-macro
     (setf (session-compiler-macros *session*)
           (acons name entry (remove name (session-compiler-macros *session*) :key #'car))))
    (define-setf-expander
     (setf (session-places *session*)
           (acons name entry (remove name (session-places *session*) :key #'car)))))
  name)

(defun define-transformer (kind args scope)
  (destructuring-bind (name parameters &rest body) args
    (multiple-value-bind (params whole env) (parse-transformer parameters)
      (install-transformer kind name
        (transformer (make-guest-function name params body scope t) whole env)))))

(defun apply-transformer (entry form env)
  (let ((fn entry) (args (cdr form)))
    (when (transformer-p entry)
      (setf fn (transformer-fn entry))
      (when (transformer-environment entry) (push env args))
      (when (transformer-whole entry) (push form args)))
    (if (procedure-p fn) (call-procedure fn args)
        (run-expander *session* fn args))))

(defun expand-once (form &optional env)
  (let* ((alias (and (symbolp form) (symbol-rewrite form env)))
         (local (and (consp form) (local-operator (car form) env)))
         (entry (cond (local (when (transformer-p (cdr local)) (cdr local)))
                      ((consp form) (cdr (assoc (car form) (session-macros *session*)))))))
    (cond (alias (values (symbol-template-form alias) t))
          (entry (values (apply-transformer entry form env) t))
          (t (values form nil)))))

(defun expand-outer (form &optional env)
  (loop for i below 256 do
    (multiple-value-bind (next changed) (expand-once form env)
      (unless changed (return (values form (plusp i))))
      (setf form next))
    finally (error "Expansion limit reached")))

(defun expand-for-compiler (form layout)
  (multiple-value-bind (next changed) (expand-once form layout)
    (when changed (return-from expand-for-compiler (values next t))))
  (let ((entry (and (not (local-operator (car form) layout))
                    (cdr (assoc (car form) (session-compiler-macros *session*))))))
    (if entry
        (let ((new (apply-transformer entry form layout)))
          (values new (not (eq new form))))
        (values form nil))))

(defun visible-syntax (entries predicate)
  ;; Discard shadowed entries before stripping runtime locations.
  (remove-if-not predicate (remove-duplicates entries :from-end t :key #'car) :key #'cdr))

(defun make-local-macro (name params body outer)
  (multiple-value-bind (plain whole env) (parse-transformer params)
    (let ((fn (etypecase outer
                (scope (make-guest-function name plain body outer t))
                (layout
                 ;; Runtime frame slots do not exist while compiling.
                 (let ((syntax (make-layout
                                :vars (visible-syntax (layout-vars outer) #'symbol-template-p)
                                :funcs (visible-syntax (layout-funcs outer) #'transformer-p))))
                   (make-compiled-procedure :code (compile-procedure name plain body syntax t)))))))
      (transformer fn whole env))))

(defun local-syntax (op specs outer)
  (let ((inner (etypecase outer (scope (copy-scope outer)) (layout (copy-layout outer))))
        (seen nil))
    (dolist (spec specs inner)
      (let ((name (variable-name (first spec))))
        (when (member name seen) (error "Duplicate syntax binding ~S" name))
        (push name seen)
        (ecase op
          (symbol-macrolet
           (when (assoc name (session-specials *session*)) (error "Special symbol macro ~S" name))
           (let ((entry (cons name (symbol-template (only-argument (cdr spec))))))
             (if (scope-p inner) (push entry (scope-vars inner)) (push entry (layout-vars inner)))))
          (macrolet
           (let ((entry (cons name (make-local-macro name (second spec) (cddr spec) outer))))
             (if (scope-p inner) (push entry (scope-funcs inner)) (push entry (layout-funcs inner))))))))))
