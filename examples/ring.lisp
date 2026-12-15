(defparameter *ring*
  (let ((n 40) (ring (cons nil nil)))
    (rplaca ring (list (lambda (x) (setq n (+ n x))) (lambda () n)))
    (rplacd ring ring)
    ring))
