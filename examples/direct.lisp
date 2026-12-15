(let ((n 40))
  (flet ((bump (x) (setq n (+ n x))))
    (list (bump 1) (bump 1) n)))
