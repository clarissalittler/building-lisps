(schedule
  (list (list 'a (lambda () (yield 1) (yield 2) 3))
        (list 'b (lambda () (yield 10) 20))))
