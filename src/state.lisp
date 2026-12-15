(in-package #:building-lisps)

;; A session survives top-level forms. A scope is captured by a procedure.
;; The remaining stacks follow the executing calls.
(defstruct session (packages (make-hash-table :test #'equal)) current-package
  functions macros specials classes compiler-macros places
  (readers (make-hash-table)))
(defstruct (symbol-template (:constructor symbol-template (form))) form)
(defstruct (transformer (:constructor transformer (fn whole environment))) fn whole environment)
(declaim (ftype function expand-once symbol-rewrite install-transformer local-syntax
               expand-assignment parse-transformer define-transformer run-expander
               apply-transformer macro-functions))
(defstruct scope vars funcs blocks)
(defvar *session*)
(defvar *dynamic* nil)
(defvar *catches* nil)
(defvar *dynamic-marker* (gensym "SPECIAL"))
(defvar *unbound-marker* (gensym "UNBOUND"))
(defvar *guest-handlers* nil)
(defvar *guest-restarts* nil)
(defvar *guest-debugger* nil)
(defvar *guest-calls* nil)

;; Like a PROCEDURE, a generic function can live in a function cell.
(defstruct guest-generic name arity rest-p order methods
  (cache (make-hash-table :test #'equal)) (hits 0) (misses 0))
(declaim (ftype function invoke-generic))
(defstruct procedure name parameters body scope)
(defmethod print-object ((fn procedure) stream)
  (print-unreadable-object (fn stream :type t)
    (write (or (procedure-name fn) 'lambda) :stream stream)))

(declaim (ftype function interpret invoke eval-body))

(defun variable-name (name)
  (unless (and (symbolp name) (not (keywordp name)) (not (member name '(nil t)))
               (not (member name lambda-list-keywords)))
    (error "Invalid variable name ~S" name))
  name)

(defun dynamic-cell (name)
  (or (assoc name *dynamic*) (assoc name (session-specials *session*))))

(defun variable-cell (name scope)
  (let ((lexical (assoc name (scope-vars scope))))
    (or (if (and lexical (not (eq (cdr lexical) *dynamic-marker*)))
            lexical
            (dynamic-cell name))
        (error "Unbound variable ~S" name))))

(defun variable-value (name scope)
  (let ((value (cdr (variable-cell name scope))))
    (when (eq value *unbound-marker*) (error "Unbound variable ~S" name))
    value))

(defun define-special (name init supplied always scope)
  (variable-name name)
  (unless (assoc name (session-specials *session*))
    (push (cons name *unbound-marker*) (session-specials *session*)))
  (let ((cell (dynamic-cell name)))
    (when (and supplied (or always (eq (cdr cell) *unbound-marker*)))
      (setf (cdr cell) (interpret init scope))))
  name)

;; Only the fresh child scope may have bindings pushed onto it. Copy its
;; header for every step so a closure created between steps keeps its view.
(defun bind-variable (name value scope specials)
  (variable-name name)
  (let ((child (copy-scope scope)))
    (when (or (member name specials) (assoc name (session-specials *session*)))
      (push (cons name value) *dynamic*)
      (setf value *dynamic-marker*))
    (push (cons name value) (scope-vars child))
    child))

(defun declarations (body)
  (let ((specials nil))
    (loop while (and (consp (car body)) (eq (caar body) 'declare)) do
      (dolist (decl (cdr (pop body)))
        (unless (eq (car decl) 'special)
          (error "Only SPECIAL declarations are supported"))
        (dolist (name (cdr decl)) (push (variable-name name) specials))))
    (values body specials)))

(defun declared-scope (scope specials)
  ;; Includes free SPECIAL declarations, which introduce no new value.
  (let ((child (copy-scope scope)))
    (dolist (name specials child)
      (push (cons name *dynamic-marker*) (scope-vars child)))))

(defun eval-let (specs body scope sequential)
  (let ((*dynamic* *dynamic*) (inner scope) (pending nil))
    (multiple-value-bind (forms specials) (declarations body)
      (dolist (spec specs)
        (destructuring-bind (name &optional init) (if (symbolp spec) (list spec) spec)
          (when (and (not sequential) (assoc name pending))
            (error "Duplicate LET name ~S" name))
          (let ((value (interpret init (if sequential inner scope))))
            (if sequential
                (setf inner (bind-variable name value inner specials))
                (push (cons name value) pending)))))
      (unless sequential
        (dolist (pair (nreverse pending))
          (setf inner (bind-variable (car pair) (cdr pair) inner specials))))
      (eval-body forms (declared-scope inner specials)))))

(defun eval-assignments (pairs scope)
  (unless (evenp (length pairs)) (error "SETQ needs name/value pairs"))
  (let ((answer nil))
    (loop for (name rhs) on pairs by #'cddr do
      (if (symbol-rewrite name scope)
          (setf answer (interpret (list 'setf name rhs) scope))
          (setf answer (interpret rhs scope)
                (cdr (variable-cell name scope)) answer)))
    answer))
