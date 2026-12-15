(let ((again nil) (log nil) (count 0))
  (let ((note (lambda (x) (setq log (cons x log)))))
    (dynamic-wind
      (lambda () (note 'enter))
      (lambda ()
        (note (call/cc (lambda (k) (setq again k) 'first))))
      (lambda () (note 'leave)))
    (setq count (+ count 1))
    (if (= count 1) (again 'second) log)))
