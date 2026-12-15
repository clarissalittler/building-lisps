(let ((credit (lambda (x) (+ x 1))))
  (let-syntax
      ((add-credit
         (sc-macro-transformer
           (lambda (form use definition)
             (list 'let '((tmp 39))
                   (list 'credit
                         (list '+ 'tmp
                               (make-syntactic-closure use nil (second form)))))))))
    (let ((credit (lambda (x) (+ x 100))) (tmp 2))
      (add-credit tmp))))
