(let ((talk (coroutine
              (lambda (x)
                (let ((reply (emit (+ x 1))))
                  (+ reply (emit (* 2 reply))))))))
  (list (talk 9) (talk 20) (talk 22) (talk 0)))
