(in-package #:building-lisps)

(defstruct guest-method qualifier specializers body)
(defstruct singleton value)

(defmethod print-object ((gf guest-generic) out)
  (print-unreadable-object (gf out) (format out "generic ~S" (guest-generic-name gf))))
(defmethod print-object ((method guest-method) out)
  (print-unreadable-object (method out)
    (format out "method ~S ~S" (guest-method-qualifier method) (guest-method-specializers method))))

(defun same-specializer (a b)
  (or (eq a b) (and (singleton-p a) (singleton-p b)
                    (eql (singleton-value a) (singleton-value b)))))

(defun method-at (gf qualifier specs)
  (find-if (lambda (method)
             (and (eq qualifier (guest-method-qualifier method))
                  (= (length (guest-method-specializers method)) (length specs))
                  (every #'same-specializer (guest-method-specializers method) specs)))
           (guest-generic-methods gf)))

(defun invalidate-methods (gf)
  (clrhash (guest-generic-cache gf)))

(defun put-method (gf qualifier specs body)
  (let ((old (method-at gf qualifier specs))
        (new (make-guest-method :qualifier qualifier :specializers specs :body body)))
    (setf (guest-generic-methods gf) (cons new (remove old (guest-generic-methods gf))))
    (invalidate-methods gf)
    new))

(defun drop-method (gf method)
  (when (member method (guest-generic-methods gf))
    (setf (guest-generic-methods gf) (remove method (guest-generic-methods gf)))
    (invalidate-methods gf))
  gf)

(defun generic-at (name arity rest-p &optional create)
  (let ((existing (cdr (assoc name (session-functions *session*) :test #'equal))))
    (cond
      ((or existing (assoc name (session-macros *session*)))
       (unless (and (guest-generic-p existing)
                    (= arity (guest-generic-arity existing))
                    (eq rest-p (guest-generic-rest-p existing)))
         (error "Incompatible generic function ~S" name))
       existing)
      (create
       (let ((gf (make-guest-generic :name name :arity arity :rest-p rest-p
                                     :order (loop for i below arity collect i))))
         (push (cons name gf) (session-functions *session*))
         gf)))))

(defun generic-parameters (params)
  (let ((parsed (parse-parameters params nil)))
    (when (parameters-optional parsed) (error "Generic functions support required and &REST only"))
    (values (parameters-required parsed) (not (null (parameters-rest parsed))))))

(defun define-generic (name parameters &optional option)
  (variable-name name)
  (multiple-value-bind (vars rest-p) (generic-parameters parameters)
    (let ((order (if option (cdr option) vars)))
      (unless (and (or (null option) (eq (car option) :argument-precedence-order))
                   (= (length order) (length vars)) (subsetp vars order))
        (error "Invalid argument precedence order"))
      (let* ((gf (generic-at name (length vars) rest-p t))
             (indices (mapcar (lambda (x) (position x vars)) order)))
        (unless (equal indices (guest-generic-order gf))
          (setf (guest-generic-order gf) indices)
          (invalidate-methods gf))
        gf))))

(defun method-specializer (form scope)
  (if (consp form)
      (destructuring-bind (op value) form
        (unless (eq op 'eql) (error "Unknown specializer ~S" form))
        (make-singleton :value (interpret value scope)))
      (find-guest-class form)))

(defun define-method (args scope)
  (let* ((name (variable-name (pop args)))
         (qualifier (when (keywordp (car args)) (pop args)))
         (params (pop args))
         (plain (mapcar (lambda (x) (if (consp x) (car x) x)) params)))
    (unless (member qualifier '(nil :before :after :around))
      (error "Unknown method qualifier ~S" qualifier))
    (multiple-value-bind (vars rest-p) (generic-parameters plain)
      (let* ((n (length vars))
             (specs (loop for arg in params repeat n collect
                      (if (symbolp arg) (find-guest-class t)
                          (destructuring-bind (var spec) arg
                            (declare (ignore var))
                            (method-specializer spec scope)))))
             (body (make-guest-function name plain args scope)))
        (put-method (generic-at name n rest-p t) qualifier specs body)))))

(defun check-generic-arity (gf arguments)
  (let ((arity (guest-generic-arity gf)))
    (unless (if (guest-generic-rest-p gf) (>= (length arguments) arity)
                (= (length arguments) arity))
      (error "Wrong argument count for ~S" (guest-generic-name gf)))))

(defun matches-argument (spec arg)
  (if (singleton-p spec) (eql (singleton-value spec) arg)
      (subclass-p (guest-class-of arg) spec)))

(defun more-specific-p (a b classes order)
  ;; A single differing position decides the comparison.
  (loop for i in order
        for x = (nth i (guest-method-specializers a))
        for y = (nth i (guest-method-specializers b))
        unless (same-specializer x y) do
          (let ((path (guest-class-precedence (nth i classes))))
            (return (cond ((singleton-p x) t) ((singleton-p y) nil)
                          (t (< (position x path) (position y path))))))))

(defun applicable-methods (gf arguments)
  (check-generic-arity gf arguments)
  (let ((classes (mapcar #'guest-class-of arguments)))
    (stable-sort
     (loop for m in (guest-generic-methods gf)
           when (every #'matches-argument (guest-method-specializers m) arguments) collect m)
     (lambda (a b) (more-specific-p a b classes (guest-generic-order gf))))))

;; Cache the ordered methods, never the result. A class tuple alone cannot
;; distinguish (EQL 0) from any other integer, so bypass it in that case.
(defun dispatch-methods (gf arguments)
  (check-generic-arity gf arguments)
  (let* ((cache (guest-generic-cache gf))
         (key (loop for x in arguments repeat (guest-generic-arity gf)
                    collect (guest-class-of x))))
    (multiple-value-bind (methods hit) (gethash key cache)
      (if hit
          (progn (incf (guest-generic-hits gf)) methods)
          (let ((ordered (applicable-methods gf arguments)))
            (incf (guest-generic-misses gf))
            (unless (some (lambda (m) (some #'singleton-p (guest-method-specializers m)))
                          (guest-generic-methods gf))
              (setf (gethash key cache) ordered))
            ordered)))))
