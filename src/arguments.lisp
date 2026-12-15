(in-package #:building-lisps)

(defstruct parameters required optional rest)

(defun parse-parameters (items macro-p)
  (let ((params (make-parameters)) (names nil) (mode :required))
    (flet ((register (name)
             (when (member name names) (error "Repeated parameter ~S" name))
             (push (variable-name name) names)))
      (dolist (item items)
        (cond ((and (eq item '&optional) (eq mode :required))
               (setf mode :optional))
              ((and (or (eq item '&rest) (and macro-p (eq item '&body)))
                    (member mode '(:required :optional)))
               (setf mode :rest))
              ((member item lambda-list-keywords)
               (error "Misplaced or unsupported parameter marker ~S" item))
              (t
               (ecase mode
                 (:required
                  (register item)
                  (push item (parameters-required params)))
                 (:optional
                  (destructuring-bind (name &optional default (flag nil flag-p))
                      (if (consp item) item (list item))
                    (register name)
                    (when flag-p (register flag))
                    (push (list name default flag) (parameters-optional params))))
                 (:rest
                  (register item)
                  (setf (parameters-rest params) item mode :done))
                 (:done (error "Unexpected parameter after rest name"))))))
      (when (eq mode :rest) (error "Missing rest parameter"))
      (setf (parameters-required params) (nreverse (parameters-required params))
            (parameters-optional params) (nreverse (parameters-optional params)))
      params)))

(defun bind-arguments (params args scope specials)
  (flet ((add (name value)
           (setf scope (bind-variable name value scope specials))))
    (dolist (name (parameters-required params))
      (unless args (error "Missing argument for ~S" name))
      (add name (pop args)))
    (dolist (spec (parameters-optional params))
      (destructuring-bind (name default flag) spec
        (let ((present (consp args)))
          (add name (if present (pop args) (interpret default scope)))
          (when flag (add flag present)))))
    (cond ((parameters-rest params) (add (parameters-rest params) args))
          (args (error "Too many arguments")))
    scope))

(defun make-guest-function (name params body scope &optional macro-p)
  (make-procedure :name name :parameters (parse-parameters params macro-p)
                  :body body :scope scope))

(defun call-procedure (fn arguments)
  (let ((*dynamic* *dynamic*)
        (*guest-calls* (if *guest-debugger*
                           (cons (cons (or (procedure-name fn) 'lambda) arguments) *guest-calls*)
                           *guest-calls*)))
    (multiple-value-bind (body specials) (declarations (procedure-body fn))
      (let* ((params (procedure-parameters fn))
             (inner (bind-arguments params arguments (procedure-scope fn) specials))
             (scope (declared-scope inner specials))
             (name (procedure-name fn)))
        (if name
            (interpret (list* 'block name body) scope)
            (eval-body body scope))))))

(defun invoke (fn &rest args)
  (etypecase fn
    (symbol (apply #'invoke (lookup fn (session-functions *session*)) args))
    (procedure (call-procedure fn args))
    (guest-generic (invoke-generic fn args))
    (function (apply fn args))))

(defun apply-guest (fn &rest arguments)
  (unless arguments (error "APPLY needs a final list"))
  (let ((tail (car (last arguments))))
    (unless (listp tail) (error "APPLY needs a final list"))
    (apply #'invoke fn (append (butlast arguments) tail))))
