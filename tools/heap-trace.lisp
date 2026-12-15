;; Six heap positions, three choices of root, two real collectors.
(load "load.lisp")
(in-package #:building-lisps)
(defun describe-word (word)
  (cond ((pointer-p word) (format nil "@~D" (payload word)))
        ((integerp word) (princ-to-string (word-integer word)))
        ((chunk-p word) "code")
        (t (princ-to-string word))))

(defun describe-cell (obj)
  (if obj
      (format nil "~A ~{~A~^ · ~}"
              (aref #("" "pair" "frame" "closure") (svref obj 0))
              (map 'list #'describe-word (subseq obj 1)))
      "free"))

(defun record-collection (policy keep text)
  (let* ((s (new-heap-session :capacity 6 :policy policy :library nil))
         (m (start-heap-machine s (compile-one text s))))
    (run-heap-machine m)
    ;; The activation has returned. Keep only the selected result.
    (setf (machine-registers m) (make-registers))
    (ecase keep
      (:both)
      (:one (setf (machine-results m)
                  (list (pair-part (heap-of m) (first (machine-results m)) 1))))
      (:none (setf (machine-results m) nil)))
    (let ((*collection-observer*
            (lambda (heap action i j)
              (format t "~A ~A ~A ~A ~A~C~A" policy keep action i j #\Tab
                      (if (machine-results m)
                          (describe-word (first (machine-results m))) "none"))
              (loop for obj across (arena-space heap) do
                (format t "~C~A" #\Tab (describe-cell obj)))
              (terpri))))
      (collect-heap m))
    (assert (= (arena-used (heap-of m)) (ecase keep (:both 5) (:one 3) (:none 0))))))

(let ((text (with-open-file (in "examples/heap-counter.lisp")
              (with-output-to-string (out)
                (loop for line = (read-line in nil) while line do (write-line line out))))))
  (dolist (policy '(:sweep :copy))
    (dolist (keep '(:both :one :none))
      (record-collection policy keep text))))
