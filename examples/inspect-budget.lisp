(handler-case (recover-tree '(+ 0 (* 1 x)) 0)
  (budget-empty (c)
    (list 'budget-empty (stuck-node c) (proposed-value c))))
