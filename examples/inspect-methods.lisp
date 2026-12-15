;; Guest inspection protocol. These examples use only class specializers.
(defun class-names (classes)
  (if classes
      (cons (class-name (car classes)) (class-names (cdr classes)))))

(defun describe-methods (methods)
  (if methods
      (cons (class-names (method-specializers (car methods)))
            (describe-methods (cdr methods)))))

(defun explain-call (fn x policy)
  (describe-methods (compute-applicable-methods fn (list x policy))))

(explain-call *simplifier* (right-child *tree*) *policy*)
