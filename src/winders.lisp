(in-package #:building-lisps)

;; A wind path is a list of (before . after) pairs, innermost first.
;; Shared tails identify the dynamic extents that stay active across a jump.
(defun cross-winds (from to target)
  (if (eq from to) target
      (let ((n (length from)) (p (length to)) (exits 0))
        (loop until (eq from to) do
          (cond ((> n p) (pop from) (decf n) (incf exits))
                (t
                 ;; Prepending while walking outward puts outer entries first.
                 (push (list :arrive to) target)
                 (pop to)
                 (decf p))))
        (dotimes (i exits) (push (list :depart) target))
        target)))

(defun wind-frame (m frame value k)
  (ecase (first frame)
    (:enter
     ;; The original before thunk just returned. Allocate a fresh path node.
     (push (second frame) (cek-winds m))
     (invoke-cek m (third frame) nil (cons (list :depart) k)))
    (:depart
     (let ((hooks (pop (cek-winds m))))
       (invoke-cek m (cdr hooks) nil (cons (list :restore value) k))))
    (:restore (give m (second frame) k))
    (:arrive
     (let ((path (second frame)))
       (invoke-cek m (caar path) nil (cons (list :inside path value) k))))
    (:inside
     ;; Reuse the destination node so later jumps can recognize the extent.
     (setf (cek-winds m) (second frame))
     (give m (third frame) k))))
