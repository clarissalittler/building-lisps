(progn
  (list 99)
  (let* ((n 40)
         (up (lambda () (setq n (+ n 1))))
         (see (lambda () n)))
    (list up see)))
