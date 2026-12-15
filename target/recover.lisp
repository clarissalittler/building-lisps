;; Compare with target/simplify.lisp. Each visit records one non-leaf.
(define-condition budget-empty (error)
  ((node :initarg :node :reader stuck-node)
   (proposal :initarg :proposal :reader proposed-value)))

(defvar *remaining* 0)
(defvar *visited* nil)

(defun recover-tree (tree limit)
  (let ((*remaining* limit) (changes 0) (paused nil))
    (labels ((ask (node proposal)
               (restart-case
                   (error 'budget-empty :node node :proposal proposal)
                 (add-budget (n)
                   (if (and (integerp n) (< 0 n))
                       (setq *remaining* n)
                       (ask node proposal)))
                 (return-partial ()
                   (setq paused t))))
             (changed (node proposal)
               (when (= *remaining* 0) (ask node proposal))
               (if paused
                   node
                   (progn
                     (setq *remaining* (- *remaining* 1))
                     (setq changes (+ changes 1))
                     proposal)))
             (combine (op a b)
               (let ((node (list op a b))
                     (identity (if (eq op '+) 0 1)))
                 (cond (paused node)
                       ((eql a identity) (changed node b))
                       ((eql b identity) (changed node a))
                       ((and (integerp a) (integerp b))
                        (changed node (funcall op a b)))
                       (t node))))
             (walk (node)
               (if (or paused (atom node))
                   node
                   (progn
                     (setq *visited* (cons node *visited*))
                     (combine (car node) (walk (second node)) (walk (third node)))))))
      (restart-case (values (walk tree) changes)
        (abandon () (values nil 'abandoned))))))

(defun trial (tree limit)
  (let ((*visited* nil))
    (list (multiple-value-list (recover-tree tree limit)) *visited*)))
