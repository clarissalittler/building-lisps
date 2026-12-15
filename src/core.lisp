(in-package #:building-lisps)

(defun primitives ()
  (list (cons '+ #'+) (cons '- #'-) (cons '* #'*) (cons '= #'=) (cons '< #'<)
        (cons 'cons #'cons) (cons 'car #'car) (cons 'cdr #'cdr)
        (cons 'list #'list) (cons 'eq #'eq) (cons 'null #'null)
        (cons 'atom #'atom) (cons 'integerp #'integerp)))

(defun binding (name env)
  (or (assoc name env) (error "Unbound name ~S" name)))

(defun lookup (name env)
  (cdr (binding name env)))

(defun extend (names values env)
  (unless (= (length names) (length values))
    (error "Expected ~D arguments, got ~D" (length names) (length values)))
  (unless (and (every (lambda (x) (and (symbolp x) (not (member x '(t nil)))))
                      names)
               (= (length names) (length (remove-duplicates names))))
    (error "Invalid binding names ~S" names))
  (pairlis names values env))

(defun literal-p (x)
  (or (integerp x) (eq x t) (null x)))

(defun let-env (specs evaluate env)
  ;; Only (name init) bindings so far. All initializers see the old ENV.
  (dolist (spec specs)
    (unless (and (consp spec) (= (length spec) 2))
      (error "Expected (name init), got ~S" spec)))
  (extend (mapcar #'first specs)
          (mapcar evaluate (mapcar #'second specs))
          env))

(defun sequence-value (forms evaluate)
  (let ((result nil))
    (dolist (form forms result)
      (setf result (funcall evaluate form)))))
