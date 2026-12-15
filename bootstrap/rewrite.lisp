;; Carry (answer remaining) through the tree. NIL means the budget ran out.
(defun changed (x n)
  (if (= n 0) nil (list x (- n 1))))
(defun combine (op a b n)
  (let ((identity (if (eq op '+) 0 1)))
    (cond ((eql a identity) (changed b n))
          ((eql b identity) (changed a n))
          ((and (integerp a) (integerp b)) (changed (funcall op a b) n))
          (t (list (list op a b) n)))))
(defun walk (node n)
  (if (atom node) (list node n)
      (let ((left (walk (second node) n)))
        (when left
          (let ((right (walk (third node) (second left))))
            (when right
              (combine (car node) (car left) (car right) (second right))))))))
(defun simplify (tree limit)
  (let ((r (walk tree limit)))
    (if r (list (car r) (- limit (second r))) (list nil 'exhausted))))

(list (simplify '(+ (* 1 x) (* 2 3)) 10)
      (simplify '(+ (* 1 x) (* 2 3)) 1)
      (simplify '(+ 0 (* 1 x)) 2))
