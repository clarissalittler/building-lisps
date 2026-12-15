(in-package #:building-lisps)

;; Arithmetic words have tag 00. Symbols and native functions are host atoms.
(defconstant +pair+ 1)
(defconstant +frame+ 2)
(defconstant +closure+ 3)

(defun tagged (payload tag) (logior (ash payload 2) tag))
(defun tag-of (x) (when (integerp x) (logand x 3)))
(defun payload (x) (ash x -2))
(defun pointer-p (x) (and (integerp x) (not (zerop (tag-of x)))))
(defun integer-word (n) (tagged n 0))
(defun word-integer (x)
  (unless (eql (tag-of x) 0) (error "Expected an integer, got word ~S" x))
  (payload x))

;; Each position holds one variable-sized object. Field zero is its tag.
;; A copying heap uses alternating address ranges [0,N) and [N,2N).
(defstruct (arena (:constructor %arena))
  policy capacity space stress (base 0) (used 0) free
  (literals (make-hash-table :test #'eq))
  (allocations 0) (collections 0) (reclaimed 0) (moved 0) (peak 0))

(defstruct (heap-session (:include session)) arena (mode :base))

(defun make-heap (capacity &key (policy :sweep) stress)
  (check-type capacity (integer 1 *))
  (check-type policy (member :sweep :copy))
  (%arena :capacity capacity :policy policy :stress stress
          :space (make-array (if (eq policy :copy) (* 2 capacity) capacity)
                             :initial-element nil)
          :free (when (eq policy :sweep) (loop for i below capacity collect i))))

(defun object-at (heap word &optional expected)
  (let ((i (and (pointer-p word) (payload word))))
    (unless (and i (<= (arena-base heap) i)
                 (< i (+ (arena-base heap) (arena-capacity heap))))
      (error "Invalid reference ~S in active space" word))
    (let ((object (aref (arena-space heap) i)))
      (unless (and object (eql (svref object 0) (tag-of word))
                   (or (not expected) (eql expected (tag-of word))))
        (error "Free cell or tag mismatch at address ~D" i))
      object)))

(defun place-object (heap object)
  ;; The caller has reserved space. No collection inside a constructor.
  (when (= (arena-used heap) (arena-capacity heap))
    (error "No reserved space for object"))
  (let ((i (if (eq (arena-policy heap) :sweep)
               (pop (arena-free heap))
               (+ (arena-base heap) (arena-used heap)))))
    (setf (aref (arena-space heap) i) object)
    (incf (arena-allocations heap))
    (incf (arena-used heap))
    (setf (arena-peak heap) (max (arena-peak heap) (arena-used heap)))
    (tagged i (svref object 0))))

(defun new-pair (heap a d)
  (place-object heap (vector +pair+ a d)))

(defun new-frame (heap parent slots)
  (let ((fields (make-array (+ slots 2) :initial-element :empty)))
    (setf (svref fields 0) +frame+ (svref fields 1) parent)
    (place-object heap fields)))

(defun new-closure (heap code frame)
  (place-object heap (vector +closure+ code frame)))

(defun visit-fields (object visit)
  ;; A closure's code is an immutable host chunk. The other fields are words.
  (loop for i from (if (= (svref object 0) +closure+) 2 1)
        below (length object) do
          (setf (svref object i) (funcall visit (svref object i)))))

(defun heap-of (m) (heap-session-arena (machine-session m)))

(defun visit-roots (m temporary visit)
  ;; VISIT returns the possibly relocated word. Rewrite the actual places
  ;; the machine will use when it continues, including suspended callers.
  (flet ((words (xs)
           (loop for cell on xs do (setf (car cell) (funcall visit (car cell)))))
         (bindings (xs)
           (dolist (pair xs) (setf (cdr pair) (funcall visit (cdr pair))))))
    (flet ((registers (r)
             (setf (registers-env r) (funcall visit (registers-env r)))
             (words (registers-stack r))
             (words (registers-args r))
             (bindings (registers-dynamic r))))
      (let ((session (machine-session m)))
        (bindings (session-functions session))
        (bindings (session-macros session))
        (bindings (session-specials session)))
      (words temporary)
      (words (machine-results m))
      (registers (machine-registers m))
      (dolist (record (machine-controls m))
        (when (mark-saved record) (registers (mark-saved record)))
        (setf (mark-key record) (funcall visit (mark-key record)))
        (let ((pending (mark-pending record)))
          (words (if (transfer-p pending) (transfer-results pending) pending)))))))

(define-condition heap-full (error)
  ((used :initarg :used) (capacity :initarg :capacity) (request :initarg :request))
  (:report (lambda (c out)
             (with-slots (used capacity request) c
               (format out "Guest heap full: ~D live of ~D slots, requested ~D"
                       used capacity request)))))
