(+ 100
   (reset
     (lambda ()
       (* 2 (shift (lambda (k) (+ (k 3) (k 4))))))))
