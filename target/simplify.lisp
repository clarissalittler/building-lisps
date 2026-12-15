;; Shared acceptance program for the direct evaluator and both VMs. Each input is a binary tree over + and *.
(defvar *rewrites-left* 0)

(defmacro with-rewrite-limit (limit &body body)
  `(let ((*rewrites-left* ,limit))
     (catch 'exhausted ,@body)))

(defun spend-rewrite ()
  (if (= *rewrites-left* 0)
      (throw 'exhausted (values nil 'exhausted))
      (setq *rewrites-left* (- *rewrites-left* 1))))

(defun simplify (tree &optional (limit 10))
  (with-rewrite-limit limit
    (labels ((changed (value)
               (spend-rewrite)
               value)
             (combine (op a b)
               (let ((identity (if (eq op '+) 0 1)))
                 (cond ((eql a identity) (changed b))
                       ((eql b identity) (changed a))
                       ((and (integerp a) (integerp b))
                        (changed (funcall op a b)))
                       (t (list op a b)))))
             (walk (node)
               (if (atom node)
                   node
                   (combine (car node) (walk (second node)) (walk (third node))))))
      (let ((answer (walk tree)))
        (values answer (- limit *rewrites-left*))))))

(list (multiple-value-list (simplify '(+ (* 1 x) (* 2 3))))
      (multiple-value-list (simplify '(+ (* 1 x) (* 2 3)) 1))
      (multiple-value-list (simplify '(+ 0 (* 1 x)) 2))
      *rewrites-left*)
