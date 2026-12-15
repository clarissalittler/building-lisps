(let ((fail nil) (choose nil) (solutions nil))
  (setq choose
    (lambda (xs)
      (let ((previous fail) (try nil))
        (call/cc
          (lambda (accept)
            (setq try
              (lambda (rest)
                (if (null rest)
                    (progn (setq fail previous) (fail))
                    (progn
                      (setq fail (lambda () (try (cdr rest))))
                      (accept (car rest))))))
            (try xs))))))
  (call/cc
    (lambda (done)
      (setq fail (lambda () (done solutions)))
      (let ((x (choose '(1 2 3))))
        (let ((y (choose '(1 2 3))))
          (if (= (+ x y) 4)
              (setq solutions (cons (list x y) solutions)))
          (fail))))))
