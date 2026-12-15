(in-package #:building-lisps)

;; Compare two variants with the Chapter 13 program on the same binary tree.
;; Keep the same order of rewrites and the same two-value interface.
(defun reduction (op a b)
  (let ((unit (if (eq op '+) 0 1)))
    (cond ((eql a unit) (values b t))
          ((eql b unit) (values a t))
          ((and (integerp a) (integerp b))
           (values (ecase op (+ (+ a b)) (* (* a b))) t))
          (t (values (list op a b) nil)))))

(defun simplify-cps (tree &optional (limit 10))
  (let ((spent 0))
    (labels ((combine (op a b k)
               (multiple-value-bind (answer changed) (reduction op a b)
                 (cond ((not changed) (later k answer))
                       ((= spent limit) :exhausted)
                       (t (incf spent) (later k answer)))))
             (walk (x k)
               (if (atom x)
                   (later k x)
                   (destructuring-bind (op left right) x
                     (later #'walk left
                            (lambda (a)
                              (later #'walk right
                                     (lambda (b) (later #'combine op a b k)))))))))
      ;; The driver returns one object. Package successes to distinguish
      ;; a successful NIL or keyword leaf from the failure signal.
      (let ((result (trampoline (later #'walk tree #'list))))
        (if (eq result :exhausted) (values nil (read-one "exhausted"))
            (values (car result) spent))))))

(defun simplify-frames (tree &optional (limit 10))
  (let ((x tree) (k nil) (mode :walk) (spent 0))
    (loop
      (ecase mode
        (:walk
         (if (atom x)
             (setf mode :give)
             (destructuring-bind (op left right) x
               (push (list :left op right) k)
               (setf x left))))
        (:give
         (unless k (return (values x spent)))
         (destructuring-bind (tag op saved) (pop k)
           (ecase tag
             (:left
              (push (list :right op x) k)
              (setf x saved mode :walk))
             (:right
              (multiple-value-bind (answer changed) (reduction op saved x)
                (when changed
                  (when (= spent limit) (return (values nil (read-one "exhausted"))))
                  (incf spent))
                (setf x answer))))))))))

(export '(simplify-cps simplify-frames))
