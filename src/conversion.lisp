(in-package #:building-lisps)

;; Phase one. Each address is still (lexical distance . slot).
(defun find-captures (code)
  (let ((free nil) (boxed nil))
    (flet ((need (address)
             (pushnew address free :test #'equal)))
      (loop for pc from 0 below (here code) by 3 do
        (multiple-value-bind (op arg) (decode code pc)
          (case op
            ((:load :store :escape) (when (plusp (car arg)) (need arg)))
            (:close
             (dolist (address (find-captures arg))
               (if (= (car address) 1)
                   (pushnew (cdr address) boxed)
                   (need (cons (1- (car address)) (cdr address))))))))))
    (setf (chunk-boxed code) (nreverse boxed)
          (chunk-free code) (nreverse free))))

(defun flat-index (code address)
  (if (zerop (car address))
      (cdr address)
      (+ (chunk-slots code)
         (or (position address (chunk-free code) :test #'equal)
             (error "Missing capture ~S" address)))))

;; Keep the byte offsets and branch targets intact. Old pool entries are harmless.
(defun rewrite (code pc op &optional arg)
  (let* ((id (position op *opcodes* :key #'first))
         (kind (second (aref *opcodes* id))))
    (setf (aref (chunk-bytes code) pc) id)
    (write-field code pc (case kind
                           (:pool (vector-push-extend arg (chunk-pool code)))
                           ((nil) 0)
                           (otherwise arg)))))

;; An immediate lambda in operator position needs no function object.
;; For FLET/LABELS prove that every use is a call in this very activation.
(defun direct-sites (code)
  (let ((unsafe (copy-list (chunk-boxed code)))
        (sites nil))
    (loop for pc from 0 below (here code) by 3 do
      (multiple-value-bind (op arg) (decode code pc)
        (cond ((and (eq op :close) (member pc (chunk-operators code)))
               (push (cons pc arg) sites))
              ((and (eq op :load) (zerop (car arg))
                    (not (member pc (chunk-operators code))))
               (pushnew (cdr arg) unsafe)))))
    (loop for (slot . start) in (chunk-definitions code)
          unless (member slot unsafe) do
            (let ((child (nth-value 1 (decode code start))))
              (push (cons start :nop) sites)
              (push (cons (+ start 3) :nop) sites)
              (dolist (pc (chunk-operators code))
                (multiple-value-bind (op arg) (decode code pc)
                  (when (and (eq op :load) (equal arg (cons 0 slot)))
                    (push (cons pc child) sites))))))
    sites))

;; NIL rejects the site. Zero is a successful answer in Common Lisp.
(defun tail-drops (code pc)
  (loop with drops = 0 do
    (multiple-value-bind (op arg) (decode code pc)
      (case op
        (:return (return drops))
        (:jump (assert (> arg pc)) (setf pc arg))
        (:unbind (incf pc 3))
        (:leave
         (let ((block (assoc pc (chunk-leaves code))))
           (unless (and block (not (member (cdr block) (chunk-boxed code))))
             (return nil)))
         (incf drops)
         (incf pc 3))
        (otherwise (return nil))))))

(defun lower-address (code pc op address)
  (let* ((index (flat-index code address))
         (cell-p (or (plusp (car address)) (member index (chunk-boxed code)))))
    (rewrite code pc
             (ecase op
               (:load (if cell-p :cell :local))
               (:store (if cell-p :set-cell :set-local))
               (:escape (if cell-p :exit-cell :exit-local)))
             index)))

;; Phase two. Each child has a recipe for gathering cells from its creator.
(defun lower-chunk (code parent mode)
  (setf (chunk-sources code)
        (map 'vector (lambda (a) (flat-index parent (cons (1- (car a)) (cdr a))))
             (chunk-free code)))
  (let ((sites (when (member mode '(:direct :tail)) (direct-sites code))))
    (loop for pc from 0 below (here code) by 3 do
      (multiple-value-bind (op arg) (decode code pc)
        (when (eq op :close) (lower-chunk arg code mode))
        (let ((site (cdr (assoc pc sites))))
          (cond ((eq site :nop) (rewrite code pc :nop))
                (site (rewrite code pc :direct site))
                ((member op '(:load :store :escape)) (lower-address code pc op arg))
                ((and (eq mode :tail) (eq op :call))
                 (let ((drops (tail-drops code (+ pc 3))))
                   (when drops (rewrite code pc :tail (cons arg drops))))))))))
  code)

(defvar *conversion-pass* nil)
(defun convert-chunk (code mode)
  (find-captures code)
  (lower-chunk code nil mode))

(defmethod finish-code ((session heap-session) code)
  (let ((mode (heap-session-mode session)))
    (if (eq mode :base) code
        (funcall (or *conversion-pass* #'convert-chunk) code mode))))
