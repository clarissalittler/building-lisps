(in-package #:building-lisps)

;; A box is a one-slot frame with no parent. A flat closure is a code
;; pointer followed by the boxes named by its source vector, possibly none.
(defun gather-cells (heap frame code)
  (let ((fields (object-at heap frame +frame+)))
    (loop for index across (chunk-sources code)
          collect (svref fields (+ 2 index)))))

(defun close-flat (m code)
  (reserve m 1)
  (let* ((heap (heap-of m))
         (cells (gather-cells heap (registers-env (machine-registers m)) code)))
    (place-object heap (apply #'vector +closure+ code cells))))

(defun closure-cells (closure)
  (loop for i from 2 below (length closure) collect (svref closure i)))

(defun install-flat-frame (m cells)
  (let* ((heap (heap-of m)) (r (machine-registers m))
         (code (registers-code r)) (locals (chunk-slots code)))
    ;; Arguments and dynamic cells are already visible in the new registers.
    (setf (registers-env r) nil)
    (reserve m (1+ (length (chunk-boxed code))) cells)
    (let* ((frame (new-frame heap nil (+ locals (length cells))))
           (fields (object-at heap frame)))
      (dolist (i (chunk-boxed code))
        (setf (svref fields (+ 2 i)) (new-frame heap nil 1)))
      (replace fields cells :start1 (+ 2 locals))
      (setf (registers-env r) frame))))

(defun flat-access (m op index)
  (let* ((heap (heap-of m)) (r (machine-registers m))
         (fields (object-at heap (registers-env r) +frame+))
         (offset (+ 2 index)))
    (when (member op '(:cell :set-cell :exit-cell))
      (setf fields (object-at heap (svref fields offset) +frame+)
            offset 2))
    (ecase op
      ((:local :cell) (setf (machine-results m) (list (svref fields offset))))
      ((:set-local :set-cell)
       (let ((value (first (machine-results m))))
         (setf (svref fields offset) value (machine-results m) (list value))))
      ((:exit-local :exit-cell) (transfer-to m :block (svref fields offset))))))

(defun enter-flat (m fn args kind drops)
  (let* ((heap (heap-of m)) (caller (machine-registers m))
         (closure (unless (chunk-p fn) (object-at heap fn +closure+)))
         (code (if closure (svref closure 1) fn))
         (cells (if closure (closure-cells closure)
                    (gather-cells heap (registers-env caller) code)))
         (dynamic (registers-dynamic caller)))
    (if drops
        (progn
          ;; Only uncaptured lexical exits can be discarded here.
          (dotimes (i drops)
            (let ((record (pop (machine-controls m))))
              (assert (eq :block (mark-kind record)))))
          ;; Retain the innermost binding cells. Older callers still own
          ;; their saved lists. Never destructively edit those lists.
          (setf dynamic (remove-duplicates dynamic :key #'car :from-end t)))
        (push (mark kind caller) (machine-controls m)))
    (setf (machine-registers m)
          (make-registers :code code :args args :dynamic dynamic))
    (install-flat-frame m cells)))
