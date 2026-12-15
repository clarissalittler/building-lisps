;; The source sends exactly the messages supplied, including END if present.
(let ((trial
        (lambda (messages)
          (let ((produce nil) (forward nil) (collect nil) (answer 'waiting))
            (setq produce
              (lambda (xs)
                (if xs
                    (progn (send 'raw (car xs)) (produce (cdr xs)))
                    'sent)))
            (setq forward
              (lambda ()
                (let ((x (receive 'raw)))
                  (if (eq x 'end)
                      (send 'squared 'end)
                      (progn (send 'squared (* x x)) (forward))))))
            (setq collect
              (lambda (sum)
                (let ((x (receive 'squared)))
                  (if (eq x 'end)
                      sum
                      (collect (+ sum x))))))
            (let ((report
                    (schedule
                      (list (list 'source (lambda () (produce messages)))
                            (list 'square forward)
                            (list 'sink (lambda () (setq answer (collect 0))))))))
              (list (car report) (car (cdr report)) answer))))))
  (list (trial '(end))
        (trial '(6 end))
        (trial '(6 7 end))
        (trial '(6 7))))
