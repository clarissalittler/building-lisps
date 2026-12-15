(schedule
  (list
    (list 'source (lambda () (send 'raw 6) 'sent))
    (list 'square (lambda ()
                    (let ((forward (lambda ()
                                     (let ((x (receive 'raw)))
                                       (send 'squared (* x x))))))
                      (forward) (forward) 'sent)))
    (list 'sink (lambda () (+ (receive 'squared) (receive 'squared))))))
