(in-package #:building-lisps)

;; The compiler uses absolute nesting levels. Instructions use distances.
(defstruct layout (level 0) vars funcs blocks)
(defvar *output-code*)
(declaim (ftype function compile-expression compile-block-body expand-for-compiler))

(defun put-op (op &optional arg)
  (emit *output-code* op arg))

(defun land (branch)
  (patch *output-code* branch))

(defun reserve-slot (layout)
  (cons (layout-level layout) (1- (incf (chunk-slots *output-code*)))))

(defun address (layout location)
  (cons (- (layout-level layout) (car location)) (cdr location)))

(defun compile-sequence (forms layout)
  (if forms
      (dolist (form forms) (compile-expression form layout))
      (put-op :const nil)))

(defun compile-if (test yes no layout)
  (compile-expression test layout)
  (let ((otherwise (put-op :if-nil)))
    (compile-expression yes layout)
    (let ((end (put-op :jump)))
      (land otherwise)
      (compile-expression no layout)
      (land end))))

(defun emit-reference (name layout write-p)
  (let ((location (cdr (assoc name (layout-vars layout)))))
    (if location
        (put-op (if write-p :store :load) (address layout location))
        (put-op (if write-p :set-special :special) name))))

(defun install-local (name layout specials)
  "Bind the primary result and report how many dynamic cells were added."
  (variable-name name)
  (let ((slot (unless (or (member name specials)
                          (assoc name (session-specials *session*)))
                (reserve-slot layout))))
    (push (cons name slot) (layout-vars layout))
    (if slot
        (progn (put-op :store (address layout slot)) 0)
        (progn (put-op :bind name) 1))))

(defun declare-free (specials layout)
  (dolist (name specials) (push (cons name nil) (layout-vars layout))))

(defun compile-bindings (op specs body outer)
  (let ((inner (copy-layout outer)) (pending nil) (dynamic-count 0))
    (multiple-value-bind (forms specials) (declarations body)
      (dolist (spec specs)
        (destructuring-bind (name &optional init) (if (symbolp spec) (list spec) spec)
          (unless (eq op 'multiple-value-bind) (compile-expression init inner))
          (if (eq op 'let*)
              (incf dynamic-count (install-local name inner specials))
              (progn
                (when (member name pending) (error "Duplicate LET name ~S" name))
                (unless (eq op 'multiple-value-bind) (put-op :push))
                (push name pending)))))
      (dolist (name pending)
        (put-op :pop)
        (incf dynamic-count (install-local name inner specials)))
      (declare-free specials inner)
      (compile-sequence forms inner)
      (when (plusp dynamic-count) (put-op :unbind dynamic-count)))))

(defun compile-parameters (params layout specials)
  (dolist (name (parameters-required params))
    (put-op :argument)
    (install-local name layout specials))
  (dolist (spec (parameters-optional params))
    (destructuring-bind (name default flag) spec
      (put-op :present)
      (when flag (put-op :push))
      (let ((absent (put-op :if-nil)))
        (put-op :argument)
        (let ((end (put-op :jump)))
          (land absent)
          (compile-expression default layout)
          (land end)))
      (install-local name layout specials)
      (when flag
        (put-op :pop)
        (install-local flag layout specials))))
  (when (parameters-rest params)
    (put-op :rest)
    (install-local (parameters-rest params) layout specials))
  (put-op :end-args))

(defun compile-procedure (name parameters body outer &optional macro-p)
  (let ((*output-code* (chunk (or name 'lambda))) (inner (copy-layout outer)))
    (incf (layout-level inner))
    (multiple-value-bind (forms specials) (declarations body)
      (compile-parameters (parse-parameters parameters macro-p) inner specials)
      (declare-free specials inner)
      (if name
          (compile-block-body name forms inner)
          (compile-sequence forms inner)))
    (put-op :return)
    *output-code*))

(defun compile-operator (op layout)
  (cond ((symbolp op)
         (let ((local (assoc op (layout-funcs layout))))
           (if local
               (put-op :load (address layout (cdr local)))
               (put-op :global op))))
        ((and (consp op) (eq (car op) 'lambda))
         (destructuring-bind (params &rest body) (cdr op)
           (put-op :close (compile-procedure nil params body layout))))
        (t (error "Invalid operator ~S" op))))

(defun compile-locals (op defs body outer)
  (let* ((inner (copy-layout outer))
         (names (mapcar #'car defs))
         (slots (loop repeat (length names) collect (reserve-slot inner))))
    (setf (layout-funcs inner) (extend names slots (layout-funcs inner)))
    (loop for (name params . forms) in defs for slot in slots do
      (push (cons (cdr slot) (here *output-code*)) (chunk-definitions *output-code*))
      (put-op :close (compile-procedure name params forms (if (eq op 'labels) inner outer)))
      (put-op :store (address inner slot)))
    (multiple-value-bind (forms specials) (declarations body)
      (declare-free specials inner)
      (compile-sequence forms inner))))

(defgeneric run-expander (session macro args))
(defmethod run-expander ((session session) macro args)
  (run-machine (start-machine (compiled-procedure-code macro) session
                              (compiled-procedure-env macro) args)))

(defun compile-call (form layout)
  (multiple-value-bind (expanded changed) (expand-for-compiler form layout)
    (if changed
        (compile-expression expanded layout)
        (progn
          (push (here *output-code*) (chunk-operators *output-code*))
          (compile-operator (car form) layout)
          (put-op :push)
          (dolist (arg (cdr form))
            (compile-expression arg layout)
            (put-op :push))
          (put-op :call (length (cdr form)))))))

(defun compile-definition (kind args layout)
  (destructuring-bind (name params &rest body) args
    (variable-name name)
    (if (eq kind 'defun)
        (progn (put-op :close (compile-procedure name params body layout))
               (put-op :define name))
        (multiple-value-bind (plain whole env) (parse-transformer params)
          (put-op :close (compile-procedure name plain body layout t))
          (if (and (eq kind 'defmacro) (null whole) (null env))
              (put-op :macro name)
              (put-op :transform (list kind name whole env)))))))

(defun compile-block-body (name forms layout)
  (let ((inner (copy-layout layout)) (slot (reserve-slot layout)))
    (push (cons name slot) (layout-blocks inner))
    (put-op :token)
    (put-op :store (address inner slot))
    (let ((exit (put-op :block)))
      (compile-sequence forms inner)
      (push (cons (put-op :leave) (cdr slot)) (chunk-leaves *output-code*))
      (land exit))))

(defun compile-expression (form layout)
  (flet ((sub (x) (compile-expression x layout)))
    (cond
      ((or (literal-p form) (keywordp form) (characterp form)) (put-op :const form))
      ((and (symbolp form) (symbol-rewrite form layout))
       (sub (symbol-template-form (symbol-rewrite form layout))))
      ((symbolp form) (emit-reference form layout nil))
      (t
       (destructuring-bind (op &rest args) form
         (case op
           (quote (destructuring-bind (x) args (put-op :const x)))
           (if (destructuring-bind (test yes &optional no) args
                 (compile-if test yes no layout)))
           (progn (compile-sequence args layout))
           ((let let*) (destructuring-bind (specs &rest body) args
                         (compile-bindings op specs body layout)))
           (setq
            (unless (evenp (length args)) (error "SETQ needs name/value pairs"))
            (unless args (put-op :const nil))
            (loop for (name rhs) on args by #'cddr do
              (if (symbol-rewrite name layout)
                  (sub (list 'setf name rhs))
                  (progn (sub rhs) (emit-reference name layout t)))))
           (lambda (compile-operator form layout))
           (function (destructuring-bind (name) args (compile-operator name layout)))
           ((flet labels) (destructuring-bind (defs &rest body) args
                            (compile-locals op defs body layout)))
           ((defun defmacro define-compiler-macro define-setf-expander)
            (compile-definition op args layout))
           ((macrolet symbol-macrolet)
            (compile-sequence (cdr args) (local-syntax op (car args) layout)))
           ((setf incf) (sub (expand-assignment op args layout)))
           (eval-when (compile-sequence (when (member :execute (car args)) (cdr args)) layout))
           ((defvar defparameter)
            (destructuring-bind (name &optional (init nil supplied)) args
              (when (and (eq op 'defparameter) (not supplied))
                (error "DEFPARAMETER needs an initializer"))
              (put-op :proclaim (variable-name name))
              (when supplied
                (let ((skip (when (eq op 'defvar) (put-op :if-nil))))
                  (sub init)
                  (put-op :set-special name)
                  (when skip (land skip))))
              (put-op :const name)))
           (multiple-value-list
            (destructuring-bind (x) args (sub x) (put-op :collect)))
           (multiple-value-bind
            (destructuring-bind (names x &rest body) args
              (sub x)
              (put-op :unpack (length names))
              (compile-bindings op names body layout)))
           (block (destructuring-bind (name &rest body) args
                    (compile-block-body name body layout)))
           (return-from
            (destructuring-bind (name &optional result) args
              (sub result)
              (put-op :escape (address layout (lookup name (layout-blocks layout))))))
           (catch
            (destructuring-bind (tag &rest body) args
              (sub tag)
              (let ((exit (put-op :catch)))
                (compile-sequence body layout)
                (put-op :leave)
                (land exit))))
           (throw
            (destructuring-bind (tag result) args
              (sub tag) (put-op :push) (sub result) (put-op :throw)))
           (unwind-protect
            (destructuring-bind (protected &rest cleanup) args
              (let ((start (put-op :protect)))
                (sub protected)
                (put-op :finish)
                (land start)
                (compile-sequence cleanup layout)
                (put-op :resume))))
           (otherwise (compile-call form layout))))))))

(defgeneric finish-code (session code))
(defmethod finish-code ((session session) code) code)

(defun compile-form (form session)
  (let ((*session* session) (*output-code* (chunk :top)))
    (compile-expression form (make-layout))
    (put-op :return)
    (finish-code session *output-code*)))
