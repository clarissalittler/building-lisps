(let ((x 40))
  (let ((f (lambda (y) (+ x y))))
    (let ((x 100))
      (f 2))))
