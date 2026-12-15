;; A tree is either a leaf or a binary object.
(defclass binary-node ()
  ((left :initarg :left :reader left-child)
   (right :initarg :right :reader right-child)))
(defclass plus-node (binary-node) ())
(defclass times-node (binary-node) ())
(defclass strategy () ())
(defclass tidy (strategy) ())
(defclass folding (tidy) ())

(defmethod operator-name ((x plus-node)) '+)
(defmethod operator-name ((x times-node)) '*)

(defun tree-object (tree)
  (if (atom tree)
      tree
      (make-instance (if (eq (car tree) '+) 'plus-node 'times-node)
                     :left (tree-object (second tree))
                     :right (tree-object (third tree)))))

(defgeneric rewrite-with (expression policy))

;; The default method returns an unchanged leaf.
(defmethod rewrite-with (x (p strategy)) x)

;; Each child can have a different class from its parent.
(defmethod rewrite-with ((x binary-node) (p strategy))
  (list (operator-name x)
        (rewrite-with (left-child x) p)
        (rewrite-with (right-child x) p)))

(defun drop-identity (form identity)
  (cond ((eql (second form) identity) (third form))
        ((eql (third form) identity) (second form))
        (t form)))

(defmethod rewrite-with ((x plus-node) (p tidy))
  (drop-identity (call-next-method) 0))

(defmethod rewrite-with ((x times-node) (p tidy))
  (drop-identity (call-next-method) 1))

(defparameter *tree* (tree-object '(+ (* 1 x) (* 2 3))))
(defparameter *policy* (make-instance 'folding))
(defparameter *simplifier* #'rewrite-with)
