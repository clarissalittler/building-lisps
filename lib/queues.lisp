((fifo
   (lambda ()
     (let ((front nil) (back nil))
       (lambda (op value)
         (if (eq op 'put)
             (progn (setq back (cons value back)) nil)
             (if (eq op 'view)
                 (append front (reverse back))
                 (progn
                   (if (null front)
                       (progn (setq front (reverse back)) (setq back nil)))
                   (let ((item (car front)))
                     (setq front (cdr front))
                     item))))))))

 (yield (lambda (x) (perform 'task (list 'yield x))))
 (spawn (lambda (name body) (perform 'task (list 'spawn name body))))
 (send (lambda (name x) (perform 'task (list 'send name x))))
 (receive (lambda (name) (perform 'task (list 'receive name)))))
