(in-package #:building-lisps)

;; Listings also serve as the interface to the guest assembler in Part XIII.
(defun code-data (code)
  (when (chunk-sources code) (error "Only linked frames can be saved"))
  (list (chunk-name code) (chunk-slots code)
        (loop for pc from 0 below (here code) by 3
              collect (multiple-value-bind (op arg) (decode code pc)
                        (when (and (eq op :const) (consp arg))
                          (error "Compound literals need a saved literal cache"))
                        (list op (if (eq op :close) (code-data arg) arg))))))

(defun assemble-data (data)
  (destructuring-bind (name slots instructions) data
    (let ((code (chunk name)))
      (setf (chunk-slots code) slots)
      (loop for (op arg) in instructions do
        (let ((opcode (intern (symbol-name op) :keyword)))
          (emit code opcode (if (eq opcode :close) (assemble-data arg) arg))))
      code)))

(defun freeze-root (session name)
  (unless (eq (heap-session-mode session) :base) (error "Expected base VM"))
  (let ((heap (heap-session-arena session)) (ids (make-hash-table))
        (queue (buffer t)))
    (labels ((edge (word)
               (cond ((pointer-p word)
                      (list :ref (or (gethash word ids)
                                     (setf (gethash word ids)
                                           (vector-push-extend word queue)))))
                     ((integerp word) (word-integer word))
                     ((or (characterp word) (symbolp word)) word)
                     (t (error "Cannot save external object ~S" word))))
             (row (word)
               (let ((fields (copy-seq (object-at heap word))))
                 (visit-fields fields #'edge)
                 (when (= +closure+ (svref fields 0))
                   (setf (svref fields 1) (code-data (svref fields 1))))
                 (coerce fields 'list))))
      (list :heap-1 name (edge (lookup name (session-specials session)))
            (loop for i from 0 while (< i (length queue))
                  collect (row (aref queue i)))))))

(defun thaw-root (data &key (policy :copy) (capacity 256) stress)
  (destructuring-bind (version name root rows) data
    (unless (eq version :heap-1) (error "Unknown image format"))
    (let* ((session (new-heap-session :library nil :capacity capacity
                                      :policy policy :stress stress))
           (heap (heap-session-arena session))
           (words (map 'vector (lambda (row) (place-object heap (coerce row 'vector))) rows)))
      (flet ((edge (x)
               (cond ((integerp x) (integer-word x))
                     ((atom x) x)
                     ((eq :ref (car x)) (aref words (second x)))
                     (t (error "Bad edge ~S" x)))))
        (loop for word across words for fields = (object-at heap word) do
          (visit-fields fields #'edge)
          (when (= +closure+ (svref fields 0))
            (setf (svref fields 1) (assemble-data (svref fields 1)))))
        (push (cons name (edge root)) (session-specials session)))
      session)))

(defun save-root (path session name)
  (let ((*print-circle* t) (*print-readably* t) (*print-pretty* nil)
        (*package* (find-package :building-lisps.names))
        (data (freeze-root session name)))
    (with-open-file (out path :direction :output :if-exists :error)
      (write data :stream out))))

(defun restore-root (path &rest options)
  ;; These files contain executable bytecode. Only load trusted images.
  (let ((*package* (find-package :building-lisps.names)) (*read-eval* nil))
    (with-open-file (in path) (apply #'thaw-root (read in) options))))

(defun inspect-root (data &optional (out *standard-output*))
  (flet ((show (x) (if (consp x) (format nil "@~D" (second x)) x)))
    (format out "~A = ~A~%" (second data) (show (third data)))
    (loop for (tag a . rest) in (fourth data) for id from 0 do
      (format out "@~D ~A ~A~{ ~A~}~%" id (ecase tag (1 "pair") (2 "frame") (3 "closure"))
              (if (= tag +closure+) (or (car a) 'lambda) (show a))
              (mapcar #'show rest)))))

(defun ring-session ()
  (let ((session (new-heap-session :library nil)))
    (heap-file "examples/ring.lisp" session)
    session))
