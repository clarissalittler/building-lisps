(let ((next
        (coroutine
          (lambda (unused)
            (handle 'choose
              (lambda ()
                (let ((x (perform 'choose '(1 2 3))))
                  (let ((y (perform 'choose '(1 2 3))))
                    (if (= (+ x y) 4)
                        (emit (list x y))
                        (perform 'choose nil)))))
              (lambda (xs resume)
                (let ((all nil))
                  (setq all
                    (lambda (rest)
                      (if rest
                          (append (resume (car rest)) (all (cdr rest)))
                          nil)))
                  (all xs)))
              list)
            'exhausted))))
  (list (next nil) (next nil) (next nil) (next nil)))
