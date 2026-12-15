(in-package #:building-lisps)

;; Every instruction has one opcode byte and a little-endian 16-bit field.
;; :pool fields index the current chunk's objects. :pc fields are byte offsets.
(defparameter *opcodes*
  #((:const :pool) (:push) (:pop) (:global :pool) (:call :n) (:return)
    (:jump :pc) (:if-nil :pc)
    (:load :pool) (:store :pool) (:close :pool) (:define :pool) (:macro :pool)
    (:argument) (:present) (:rest) (:end-args)
    (:special :pool) (:set-special :pool) (:proclaim :pool) (:bind :pool)
    (:unbind :n) (:collect) (:unpack :n)
    (:token) (:block :pc) (:catch :pc) (:leave) (:escape :pool) (:throw)
    (:protect :pc) (:finish) (:resume)
    ;; Part VI adds instructions without renumbering the old ones.
    (:local :n) (:set-local :n) (:exit-local :n)
    (:cell :n) (:set-cell :n) (:exit-cell :n)
    (:nop) (:direct :pool) (:tail :pool) (:transform :pool)))

(defun buffer (type)
  (make-array 16 :element-type type :adjustable t :fill-pointer 0))

(defstruct (chunk (:constructor chunk (name)))
  name (slots 0) (bytes (buffer '(unsigned-byte 8))) (pool (buffer t))
  ;; Source facts recorded before lowering, indexed by byte offset or slot.
  operators definitions leaves
  ;; FREE uses the old addresses. SOURCES indexes the creator's flat frame.
  free boxed sources)

(defmethod print-object ((code chunk) out)
  (print-unreadable-object (code out)
    (format out "code ~A" (chunk-name code))))

(defun here (code) (length (chunk-bytes code)))

(defun write-field (code pc number)
  (unless (typep number '(unsigned-byte 16))
    (error "Operand ~S does not fit in two bytes" number))
  (setf (aref (chunk-bytes code) (+ pc 1)) (ldb (byte 8 0) number)
        (aref (chunk-bytes code) (+ pc 2)) (ldb (byte 8 8) number)))

(defun emit (code op &optional operand)
  (let* ((index (or (position op *opcodes* :key #'car) (error "Unknown opcode ~S" op)))
         (kind (second (aref *opcodes* index)))
         (field (case kind
                  (:pool (vector-push-extend operand (chunk-pool code)))
                  ((nil) 0)
                  (otherwise (or operand 0))))
         (start (here code)))
    (dolist (octet (list index 0 0))
      (vector-push-extend octet (chunk-bytes code)))
    (write-field code start field)
    start))

(defun patch (code pc)
  (write-field code pc (here code)))

(defun decode (code pc)
  (let* ((bytes (chunk-bytes code))
         (entry (aref *opcodes* (aref bytes pc)))
         (field (+ (aref bytes (+ pc 1)) (ash (aref bytes (+ pc 2)) 8))))
    (values (car entry)
            (case (second entry)
              (:pool (aref (chunk-pool code) field))
              ((nil) nil)
              (otherwise field))
            (second entry))))

(defun instruction-line (code pc out)
  (multiple-value-bind (op arg kind) (decode code pc)
    (format out "~4,'0D  " pc)
    (dotimes (i 3) (format out "~2,'0X " (aref (chunk-bytes code) (+ pc i))))
    (format out " ~A" op)
    (when kind (format out " ~S" arg))))

(defun listing (code &optional (out *standard-output*))
  (let ((*package* (find-package :building-lisps.names)) (*print-pretty* nil))
    (format out "~&~A (~D slots)~%" (chunk-name code) (chunk-slots code))
    (when (chunk-sources code)
      (format out "  free ~S  sources ~S  box locals ~S~%"
              (chunk-free code) (chunk-sources code) (chunk-boxed code)))
    (loop for pc from 0 below (here code) by 3 do
      (instruction-line code pc out)
      (terpri out))
    (dolist (item (remove-duplicates (loop for x across (chunk-pool code)
                                           when (chunk-p x) collect x)))
      (listing item out)))
  (values))
