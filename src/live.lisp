(in-package #:building-lisps)

(defstruct namespace name exports (symbols (make-hash-table :test #'equal)))

(defun named-space (name session)
  (or (gethash name (session-packages session))
      (error "Unknown guest package ~A" name)))

(defun package-directive (op args session)
  (destructuring-bind (name &rest options) args
    (check-type name keyword)
    (if (eq op 'in-package)
        (progn
          (when options (error "IN-PACKAGE takes one name"))
          (setf (session-current-package session) (named-space (string name) session)))
        (let ((use (remove :export options :key #'car))
              (exports (loop for (kind . names) in options
                             when (eq kind :export) append names)))
          (unless (and (equal use '((:use :cl))) (every #'keywordp exports))
            (error "Expected (:use :cl) and keyword exports"))
          (let* ((key (string name)) (old (gethash key (session-packages session))))
            (when (and old (not (equal exports (namespace-exports old))))
              (error "Inconsistent package definition ~A" name))
            (or old (setf (gethash key (session-packages session))
                          (make-namespace :name key :exports exports))))))))

(defun resolve-token (token session)
  (let* ((word (string-upcase token)) (split (position #\: word))
         (space (if split (named-space (subseq word 0 split) session)
                    (session-current-package session)))
         (private (and split (eql (search "::" word) split)))
         (name (if split (subseq word (+ split (if private 2 1))) word)))
    (when (or (zerop (length name)) (find #\: name)) (error "Bad name ~A" token))
    ;; Reuse the early reader's token grammar and numeric syntax.
    (let ((ordinary (atom-from-token name t)))
      (when (and split (integerp ordinary)) (error "Expected symbol ~A" token))
      (when (and split (not private)
                 (not (member name (namespace-exports space) :test #'string=)))
        (error "Private name ~A" token))
      (if (or (null space) (integerp ordinary) (eq (symbol-package ordinary) (find-package :cl)))
          ordinary
          (or (gethash name (namespace-symbols space))
              (setf (gethash name (namespace-symbols space)) (make-symbol name)))))))

;; The only foreign entry point in the lab. No guest-supplied addresses.
#+sbcl (sb-alien:define-alien-routine ("abs" c-absolute) sb-alien:int (x sb-alien:int))
(defun foreign-abs (x)
  (check-type x (integer -2147483647 2147483647))
  #+sbcl (c-absolute x)
  #-sbcl (error "The foreign lab requires SBCL"))
