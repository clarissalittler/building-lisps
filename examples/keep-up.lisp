(let* ((n 40)
       (up (lambda () (setq n (+ n 1))))
       (see (lambda () n)))
  (car (list up see)))
