;; A runnable entry is (name thunk). A blocked entry is (name resume value).
;; Each run owns its channels. A channel holds a FIFO for each direction.
((schedule
   (lambda (jobs)
     (let ((ready (fifo)) (waiting 0) (channels nil) (history nil)
           (second (lambda (xs) (car (cdr xs))))
           (third (lambda (xs) (car (cdr (cdr xs)))))
           (enqueue nil) (wake nil) (record nil) (find-channel nil)
           (exchange nil) (process nil) (start nil) (dispatch nil))

       (setq enqueue (lambda (name thunk) (ready 'put (list name thunk))))
       (setq wake (lambda (name resume x) (enqueue name (lambda () (resume x)))))
       (setq record
         (lambda (name action data)
           (setq history (cons (list name action data) history))
           (if observe (observe name action data (ready 'view nil) waiting))))

       (setq find-channel
         (lambda (key rest)
           (if (null rest)
               (let ((pair (cons (fifo) (fifo))))
                 (setq channels (cons (cons key pair) channels))
                 pair)
               (if (eq key (car (car rest)))
                   (cdr (car rest))
                   (find-channel key (cdr rest))))))

       (setq exchange
         (lambda (name resume request)
           (let ((sending (eq (car request) 'send))
                 (key (second request)) (value (third request)))
             (let ((pair (find-channel key channels)))
               (let ((mine (if sending (car pair) (cdr pair)))
                     (other (if sending (cdr pair) (car pair))))
                 (let ((peer (other 'take nil)))
                   (if peer
                       (progn
                         (setq waiting (- waiting 1))
                         (wake (car peer) (second peer) (if sending value nil))
                         (wake name resume (if sending nil (third peer)))
                         (record name 'match (list key (car peer))))
                       (progn
                         (mine 'put (list name resume value))
                         (setq waiting (+ waiting 1))
                         (record name (car request) key)))))))))

       (setq process
         (lambda (name reply)
           (if (eq (car reply) 'done)
               (record name 'done (second reply))
               (let ((request (second reply)) (resume (third reply)))
                 (let ((op (car request)) (arg (second request)))
                   (if (eq op 'yield)
                       (progn (wake name resume nil) (record name 'yield arg))
                       (if (eq op 'spawn)
                           (progn (start arg (third request))
                                  (wake name resume nil)
                                  (record name 'spawn arg))
                           (if (if (eq op 'send) t (eq op 'receive))
                               (exchange name resume request)
                               (bad-request request)))))))))

       (setq start
         (lambda (name body)
           (enqueue name
             (lambda ()
               (handle 'task body
                 (lambda (request resume) (list 'pause request resume))
                 (lambda (answer) (list 'done answer)))))))

       (setq dispatch
         (lambda ()
           (let ((job (ready 'take nil)))
             (if job
                 (progn (process (car job) ((second job))) (dispatch))
                 (list (if (= waiting 0) 'finished 'blocked)
                       waiting (reverse history))))))

       (let ((install nil))
         (setq install
           (lambda (rest)
             (if rest
                 (progn (start (car (car rest)) (second (car rest)))
                        (install (cdr rest))))))
         (install jobs))
       (if observe (observe nil 'start nil (ready 'view nil) 0))
       (dispatch)))))
