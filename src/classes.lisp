(in-package #:building-lisps)

;; The host stores records. The guest decides inheritance and slot layout.
(defstruct guest-class name parents precedence direct-slots slots constructible)
(defstruct guest-instance class fields)
(defstruct field-spec name initargs default readers writers)

(defmethod print-object ((class guest-class) out)
  (print-unreadable-object (class out) (format out "class ~A" (guest-class-name class))))

(defmethod print-object ((object guest-instance) out)
  (print-unreadable-object (object out)
    (let ((class (guest-instance-class object)))
      (prin1 (guest-class-name class) out)
      ;; Keep ordinary instance printing finite even for cyclic structures.
      (when (find 'condition (guest-class-precedence class) :key #'guest-class-name)
        (dolist (field (guest-instance-fields object))
          (unless (eq (cdr field) *unbound-marker*)
            (format out " ~A=~S" (car field) (cdr field))))))))

(defun find-guest-class (name &optional (errorp t))
  (or (cdr (assoc name (session-classes *session*)))
      (when errorp (error "Unknown class ~S" name))))

(defun subclass-p (class parent)
  (not (null (member parent (guest-class-precedence class)))))

(defun precedence-list (class)
  ;; Every local order (C P1 P2 ...) contributes adjacent edges.
  ;; A parent's computed tie breaks are NOT additional constraints.
  (let* ((remaining (remove-duplicates
                     (cons class (loop for p in (guest-class-parents class)
                                       append (guest-class-precedence p)))))
         (edges (loop for c in remaining append
                  (loop for (a b) on (cons c (guest-class-parents c)) while b
                        collect (cons a b))))
         (chosen nil))
    (loop while remaining do
      (let* ((free (remove-if (lambda (c) (rassoc c edges)) remaining))
             (next (if (null (cdr free)) (car free)
                       (loop for child in chosen
                             thereis (find-if (lambda (p) (member p free))
                                              (guest-class-parents child))))))
        (unless next (error "Inconsistent superclass order for ~S" (guest-class-name class)))
        (push next chosen)
        (setf remaining (remove next remaining)
              edges (remove next edges :key #'car))))
    (nreverse chosen)))

(defun effective-slots (precedence)
  ;; Combine same-named slots, nearest first. NIL as an explicit default
  ;; has a thunk of its own, distinct from an absent default.
  (let ((result nil))
    (dolist (class precedence (nreverse result))
      (dolist (spec (guest-class-direct-slots class))
        (let ((prior (find (field-spec-name spec) result :key #'field-spec-name)))
          (if prior
              (progn
                (setf (field-spec-initargs prior)
                      (union (field-spec-initargs prior) (field-spec-initargs spec)))
                (unless (field-spec-default prior)
                  (setf (field-spec-default prior) (field-spec-default spec))))
              (push (copy-field-spec spec) result)))))))

(defun build-class (name parents slots &optional constructible)
  (let ((class (make-guest-class :name name :parents parents
                                 :direct-slots slots :constructible constructible)))
    (setf (guest-class-precedence class) (precedence-list class)
          (guest-class-slots class) (effective-slots (guest-class-precedence class)))
    class))

(defun install-builtins ()
  (dolist (row '((t) (standard-object t) (class standard-object) (standard-class class)
                 (method standard-object) (standard-method method)
                 (function t) (generic-function function standard-object)
                 (standard-generic-function generic-function)
                 (number t) (real number) (rational real) (integer rational)
                 (sequence t) (list sequence) (cons list) (symbol t) (null symbol list)
                 (condition t) (warning condition) (serious-condition condition)
                 (error serious-condition)))
    (push (cons (car row) (build-class (car row) (mapcar #'find-guest-class (cdr row)) nil))
          (session-classes *session*))))

(declaim (ftype function guest-method-p))
(defun guest-class-of (value)
  (if (guest-instance-p value)
      (guest-instance-class value)
      (find-guest-class
       (cond ((null value) 'null) ((symbolp value) 'symbol)
             ((integerp value) 'integer) ((consp value) 'cons)
             ((guest-generic-p value) 'standard-generic-function)
             ((or (procedure-p value) (functionp value)) 'function)
             ((guest-class-p value) 'standard-class)
             ((guest-method-p value) 'standard-method)
             (t t)))))

(defun guest-typep (object type)
  (let ((parent (if (guest-class-p type) type (find-guest-class type nil))))
    (and parent (subclass-p (guest-class-of object) parent))))

(defun parse-field (raw scope)
  (destructuring-bind (name &rest options) (if (symbolp raw) (list raw) raw)
    (let ((field (make-field-spec :name (variable-name name))))
      (unless (evenp (length options)) (error "Incomplete slot options for ~S" name))
      (loop for (key value) on options by #'cddr do
        (case key
          (:initarg
           (unless (keywordp value) (error "Expected a keyword initarg"))
           (push value (field-spec-initargs field)))
          (:initform
           (when (field-spec-default field) (error "Repeated initform for ~S" name))
           (setf (field-spec-default field) (make-guest-function nil nil (list value) scope)))
          (:reader (push (variable-name value) (field-spec-readers field)))
          (:writer (push (variable-name value) (field-spec-writers field)))
          (:accessor
           (push (variable-name value) (field-spec-readers field))
           (push (list 'setf value) (field-spec-writers field)))
          (otherwise (error "Unsupported slot option ~S" key))))
      field)))

(defun allocate-guest (class)
  (make-guest-instance
   :class class :fields (loop for spec in (guest-class-slots class)
                               collect (cons (field-spec-name spec) *unbound-marker*))))

(defun field-cell (object name)
  (or (assoc name (guest-instance-fields object)) (error "No slot ~S" name)))

(defun guest-slot-value (object name)
  (let ((value (cdr (field-cell object name))))
    (if (eq value *unbound-marker*) (error "Unbound slot ~S" name) value)))

(defun check-initargs (class arguments)
  (unless (evenp (length arguments)) (error "Missing initialization value"))
  (loop for (key) on arguments by #'cddr do
    (unless (some (lambda (spec) (member key (field-spec-initargs spec)))
                  (guest-class-slots class))
      (error "Unknown initarg ~S" key))))

(defun initialize-fields (object arguments)
  (let ((class (guest-instance-class object)))
    (check-initargs class arguments)
    (loop for spec in (guest-class-slots class)
          for cell in (guest-instance-fields object)
          for supplied = (loop for tail on arguments by #'cddr
                               when (member (car tail) (field-spec-initargs spec)) return tail)
          do (cond (supplied (setf (cdr cell) (second supplied)))
                   ((and (eq (cdr cell) *unbound-marker*) (field-spec-default spec))
                    (setf (cdr cell) (invoke (field-spec-default spec))))))
    object))
