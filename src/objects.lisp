(in-package #:building-lisps)

(defun reader-body (slot)
  (lambda (object) (guest-slot-value object slot)))

(defun writer-body (slot)
  (lambda (value object) (setf (cdr (field-cell object slot)) value)))

(defun accessor-plans (class)
  (loop for field in (guest-class-direct-slots class)
        for slot = (field-spec-name field) append
        (append
         (loop for name in (field-spec-readers field)
               collect (list name (list class) (reader-body slot)))
         (loop for name in (field-spec-writers field)
               collect (list name (list (find-guest-class t) class) (writer-body slot))))))

(defun define-guest-class (name parents slots scope conditionp)
  (variable-name name)
  (when (find-guest-class name nil) (error "Class already defined ~S" name))
  (let* ((root (find-guest-class (if conditionp 'condition 'standard-object)))
         (supers (if parents
                     (loop for parent in parents collect
                       (or (find-guest-class parent nil)
                           (error (if conditionp "Unknown condition parent ~S" "Unknown class ~S")
                                  parent)))
                     (list root)))
         (fields (mapcar (lambda (spec) (parse-field spec scope)) slots)))
    (dolist (parent supers)
      (unless (and (subclass-p parent root)
                   (or conditionp (eq parent root) (guest-class-constructible parent)))
        (error "Unsupported superclass ~S" parent)))
    (unless (= (length fields) (length (remove-duplicates fields :key #'field-spec-name)))
      (error "Duplicate slot name"))
    (let* ((class (build-class name supers fields (not conditionp)))
           (plans (accessor-plans class)))
      ;; Validate every generated method before publishing the new class.
      (unless (= (length plans) (length (remove-duplicates plans :key #'car :test #'equal)))
        (error "Duplicate accessor name"))
      (loop for (key specs) in plans do (generic-at key (length specs) nil))
      (push (cons name class) (session-classes *session*))
      (loop for (key specs body) in plans do
        (put-method (generic-at key (length specs) nil t) nil specs body))
      (if conditionp name class))))

(defun make-guest-instance-from (designator &rest arguments)
  (let ((class (if (guest-class-p designator) designator (find-guest-class designator))))
    (unless (guest-class-constructible class) (error "Cannot construct ~S" class))
    (check-initargs class arguments)
    (let ((object (allocate-guest class)))
      (apply #'invoke 'initialize-instance object arguments)
      object)))

(defun guest-find-method (gf qualifiers specializers &optional (errorp t))
  (or (and (not (cdr qualifiers)) (method-at gf (car qualifiers) specializers))
      (when errorp (error "Method not found on ~S" gf))))

(defun meta-function (name fn)
  ;; Non-ANSI inspection names live in the guest's symbol package.
  (cons (read-one name) fn))

(defun object-functions ()
  (list (cons 'consp #'consp) (cons 'typep #'guest-typep)
        (cons 'find-class #'find-guest-class)
        (cons 'class-name #'guest-class-name)
        (cons 'class-of #'guest-class-of)
        (cons 'make-instance #'make-guest-instance-from)
        (cons 'slot-value #'guest-slot-value)
        (cons 'slot-boundp (lambda (object slot)
                             (not (eq (cdr (field-cell object slot)) *unbound-marker*))))
        (cons 'slot-makunbound (lambda (object slot)
                                 (setf (cdr (field-cell object slot)) *unbound-marker*) object))
        (cons 'compute-applicable-methods #'applicable-methods)
        (cons 'find-method #'guest-find-method)
        (cons 'remove-method #'drop-method)
        (cons 'method-qualifiers (lambda (method)
                                   (let ((q (guest-method-qualifier method))) (when q (list q)))))
        (meta-function "class-direct-superclasses" (lambda (c) (copy-list (guest-class-parents c))))
        (meta-function "class-precedence-list" (lambda (c) (copy-list (guest-class-precedence c))))
        (meta-function "generic-function-methods" (lambda (gf) (copy-list (guest-generic-methods gf))))
        (meta-function "method-specializers" (lambda (m) (copy-list (guest-method-specializers m))))
        (meta-function "dispatch-counts"
                       (lambda (gf) (list (guest-generic-hits gf) (guest-generic-misses gf)
                                          (hash-table-count (guest-generic-cache gf)))))))

(defun bootstrap-objects ()
  (install-builtins)
  (put-method (generic-at 'initialize-instance 1 t t) nil
              (list (find-guest-class 'standard-object))
              (lambda (object &rest arguments) (initialize-fields object arguments))))
