(in-package #:building-lisps)

;; Measure one chunk at a time, omitting startup. Sampling forces a collection
;; at END-ARGS, and after return with only the result and session as roots.
(defun probe (text mode &key (capacity 256) (policy :copy) sample)
  (let* ((s (new-heap-session :mode mode :policy policy :capacity capacity :library nil))
         (m (start-heap-machine s (compile-one text s)))
         (h (heap-of m)) (peak 0) (closes 0) (direct 0) (tails 0))
    (loop until (machine-done m) do
      (let* ((r (machine-registers m))
             (op (decode (registers-code r) (registers-pc r))))
        (setf peak (max peak (length (machine-controls m))))
        (case op
          (:close (incf closes))
          (:direct (incf direct))
          (:tail (incf tails))
          (:end-args
           (when sample
             (collect-heap m)
             (funcall sample m))))
        (vm-step m #'heap-instruction)))
    (setf (machine-registers m) (make-registers))
    (collect-heap m)
    (values (list :allocated (arena-allocations h) :live (arena-used h)
                  :peak peak :close closes :direct direct :tail tails)
            (export-words h (machine-results m)))))
