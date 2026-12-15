;; Each entry is a name and its initializer, evaluated in order.
((emit (lambda (value) (perform 'emit value)))

 (coroutine
   (lambda (body)
     (let ((state 'new) (next nil))
       (lambda (input)
         (if (eq state 'done) '(closed)
             (if (eq state 'running) '(busy)
                 (let ((start (eq state 'new)) (resume next))
                   (setq next nil)
                   (setq state 'running)
                   (let ((reply
                           (if start
                               (handle 'emit
                                 (lambda () (body input))
                                 (lambda (value k) (list 'yield value k))
                                 (lambda (value) (list 'done value)))
                               (resume input))))
                     (setq state (car reply))
                     (if (eq state 'yield) (setq next (car (cdr (cdr reply)))))
                     (list state (car (cdr reply))))))))))))
