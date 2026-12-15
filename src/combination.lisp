(in-package #:building-lisps)

(defun run-guest-method (gf method args ordered next)
  (let ((body (guest-method-body method)))
    ;; Built-in methods, such as slot readers, already have host code.
    (when (functionp body) (return-from run-guest-method (apply body args)))
    (let ((fn (copy-procedure body)) (scope (copy-scope (procedure-scope body))))
      (flet ((continue-with (&rest replacement)
               (when (and replacement
                          (not (equal ordered (applicable-methods gf replacement))))
                 (error "Changed applicable methods for ~S" (guest-generic-name gf)))
               (unless next (error "No next method for ~S" (guest-generic-name gf)))
               (funcall next (or replacement args))))
        ;; These two functions have lexical scope. A helper closure made by
        ;; the method can call them even during a different generic call.
        (setf (scope-funcs scope)
              (list* (cons 'call-next-method #'continue-with)
                     (cons 'next-method-p (lambda () (not (null next))))
                     (scope-funcs scope))
              (procedure-scope fn) scope)
        (call-procedure fn args)))))

(defun invoke-generic (gf args)
  (let* ((ordered (dispatch-methods gf args))
         (primary (remove-if #'guest-method-qualifier ordered))
         (before (remove-if-not (lambda (m) (eq :before (guest-method-qualifier m))) ordered))
         (after (reverse (remove-if-not (lambda (m) (eq :after (guest-method-qualifier m))) ordered)))
         (around (remove-if-not (lambda (m) (eq :around (guest-method-qualifier m))) ordered)))
    (unless ordered (error "No applicable method for ~S" (guest-generic-name gf)))
    (unless primary (error "No primary method for ~S" (guest-generic-name gf)))
    (labels ((run-primary (chain values)
               (run-guest-method gf (car chain) values ordered
                 (when (cdr chain)
                   (lambda (new) (run-primary (cdr chain) new)))))
             (core (values)
               (dolist (method before) (run-guest-method gf method values ordered nil))
               (multiple-value-prog1 (run-primary primary values)
                 (dolist (method after) (run-guest-method gf method values ordered nil))))
             (wrap (chain values)
               (if chain
                   (run-guest-method gf (car chain) values ordered
                     (lambda (new) (wrap (cdr chain) new)))
                   (core values))))
      (wrap around args))))
