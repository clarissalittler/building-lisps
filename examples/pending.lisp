(labels ((walk (n)
           (if (= n 0) 34 (+ 1 (walk (- n 1))))))
  (walk 8))
