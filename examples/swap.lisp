;; Two single-store places. The store variables double as saved values.
(defmacro swap (a b &environment env)
  (labels ((bindings (names forms)
             (if names
                 (cons (list (car names) (car forms))
                       (bindings (cdr names) (cdr forms))))))
    (multiple-value-bind (at av as aw ar) (get-setf-expansion a env)
      (multiple-value-bind (bt bv bs bw br) (get-setf-expansion b env)
        `(let* (,@(bindings at av)
                ,@(bindings bt bv)
                (,(car bs) ,ar)
                (,(car as) ,br))
           ,aw
           ,bw
           nil)))))

(let ((pair (cons 2 40)) (calls 0))
  (flet ((fetch () (setq calls (+ calls 1)) pair))
    (swap (car (fetch)) (cdr (fetch)))
    (list pair calls)))
