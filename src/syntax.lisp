(in-package #:building-lisps)

;; The expander removes these wrappers before the Lisp-1 sees a form.
(defstruct (marked (:constructor mark-name (name meaning))) name meaning)
(defstruct (closed-syntax (:constructor seal (environment open form))) environment open form)
(defstruct (syntax-binding (:constructor syntax-binding (transform))) transform)
(defvar *syntax-counter* 0)
(defvar *syntax-fuel* 0)
(defparameter *let-syntax* (read-one "let-syntax"))
(declaim (ftype function rules-transformer))

(defun identifier-p (x)
  (or (marked-p x) (and (symbolp x) (not (literal-p x)))))

(defun spelling (x) (if (marked-p x) (marked-name x) x))

(defun meaning (id environment)
  (let ((entry (assoc id environment)))
    (cond (entry (cdr entry))
          ((marked-p id) (marked-meaning id))
          (t id))))

(defun fresh-name (id)
  (unless (identifier-p id) (error "Expected an identifier"))
  (make-symbol (format nil "~A-~D" (spelling id) (incf *syntax-counter*))))

(defun introducer (environment)
  ;; One table per expansion. An introduced binder and its references
  ;; must receive the very same key.
  (let ((table (make-hash-table :test #'eq)))
    (lambda (id)
      (or (gethash id table)
          (setf (gethash id table) (mark-name (spelling id) (meaning id environment)))))))

(defun syntax-datum (tree)
  (if (consp tree)
      (cons (syntax-datum (car tree)) (syntax-datum (cdr tree)))
      (spelling tree)))

(defun open-syntax (form rename)
  (cond ((closed-syntax-p form)
         (let ((local (introducer (closed-syntax-environment form)))
               (open (closed-syntax-open form)))
           (open-syntax (closed-syntax-form form)
                        (lambda (id) (funcall (if (member id open) rename local) id)))))
        ((identifier-p form) (funcall rename form))
        ((consp form) (cons (open-syntax (car form) rename) (open-syntax (cdr form) rename)))
        (t form)))

(defun sc-transformer (expression definition)
  ;; The transformer itself is a guest Lisp-1 computation. Its lexical
  ;; environment supplies the operation that packages up use-site code.
  (let* ((builtins (acons (read-one "make-syntactic-closure") #'seal
                          (acons 'second #'second (acons 'third #'third (primitives)))))
         (fn (lisp-1 expression builtins)))
    (lambda (form use)
      (let ((result (lisp-1 (list (list 'quote fn) (list 'quote form)
                                  (list 'quote use) (list 'quote definition)) builtins)))
        (open-syntax result (introducer definition))))))

(defun syntax-transformer (spec env)
  (cond ((eq (car spec) (read-one "syntax-rules")) (rules-transformer (cdr spec) env))
        ((eq (car spec) (read-one "sc-macro-transformer"))
         (destructuring-bind (fn) (cdr spec) (sc-transformer fn env)))
        (t (error "Unknown syntax transformer ~S" (car spec)))))

(defun syntax-extend (names meanings env)
  (unless (and (every #'identifier-p names)
               (= (length names) (length (remove-duplicates names))))
    (error "Invalid syntax bindings"))
  (pairlis names meanings env))

(defun expand-syntax (form env)
  (flet ((walk (x) (expand-syntax x env))
         (body (xs inner) (mapcar (lambda (x) (expand-syntax x inner)) xs)))
    (cond
      ((literal-p form) form)
      ((identifier-p form)
       (let ((binding (meaning form env)))
         (when (syntax-binding-p binding) (error "Macro used as a value"))
         binding))
      ((atom form) (error "Unexpected syntax ~S" form))
      (t
       (let* ((head (car form)) (args (cdr form))
              (op (and (identifier-p head) (meaning head env))))
         (cond
           ((syntax-binding-p op)
            (when (minusp (decf *syntax-fuel*)) (error "Expansion limit reached"))
            (walk (funcall (syntax-binding-transform op) form env)))
           ((eq op *let-syntax*)
            (let* ((defs (first args))
                   (functions (mapcar (lambda (d) (syntax-binding (syntax-transformer (second d) env)))
                                      defs))
                   (inner (syntax-extend (mapcar #'first defs) functions env)))
              (cons 'progn (body (rest args) inner))))
           ((eq op 'quote) (list 'quote (syntax-datum (only-argument args))))
           ((eq op 'let)
            (let* ((specs (first args)) (names (mapcar #'first specs))
                   (unique (mapcar #'fresh-name names))
                   (inner (syntax-extend names unique env)))
              (list* 'let (mapcar (lambda (n s) (list n (walk (second s)))) unique specs)
                     (body (rest args) inner))))
           ((eq op 'lambda)
            (let* ((names (first args)) (unique (mapcar #'fresh-name names)))
              (list* 'lambda unique (body (rest args) (syntax-extend names unique env)))))
           (t (mapcar #'walk form))))))))

(defun syntax-source (source &optional expand-only)
  (let ((*rules-reader* t) (*syntax-counter* 0) (*syntax-fuel* 256))
    (let ((expanded (expand-syntax (read-one source) nil)))
      (if expand-only expanded (lisp-1 expanded)))))

(export '(syntax-source))
