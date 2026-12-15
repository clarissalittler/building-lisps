(let ((credit (lambda (x) (+ x 1))))
  (let-syntax
      ((add-credit
         (syntax-rules ()
           ((_ x) (let ((tmp 39)) (credit (+ tmp x)))))))
    (let ((credit (lambda (x) (+ x 100))) (tmp 2))
      (add-credit tmp))))
