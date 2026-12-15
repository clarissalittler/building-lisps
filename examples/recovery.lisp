(flet ((run (choice)
         (handler-bind
             ((budget-empty
                (lambda (c)
                  (when (eql (proposed-value c) 6)
                    (apply #'invoke-restart choice)))))
           (trial '(+ (* 1 x) (* 2 3)) 1))))
  (list (run '(add-budget 1))
        (run '(return-partial))
        (run '(abandon))))
