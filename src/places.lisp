(in-package #:building-lisps)

;; One private operator for Part X's generated slot writers.
(defvar *store-slot* (gensym "STORE-SLOT"))

(defun store-slot (op value instance &optional name)
  (if (eq op 'slot-value)
      (setf (cdr (field-cell instance name)) value)
      (let ((writer (generic-at (list 'setf op) 2 nil)))
        (unless writer (error "No writer for ~S" op))
        (invoke writer value instance))))

(defun place-expansion (place &optional env)
  (let* ((place (expand-outer place env))
         (store (gensym "NEW"))
         (op (and (consp place) (car place)))
         (entry (cdr (assoc op (session-places *session*)))))
    (cond
      ((symbolp place)
       (values nil nil (list store) (list 'setq (variable-name place) store) place))
      (entry (apply-transformer entry place env))
      ((consp place)
       (let* ((forms (cdr place)) (temps (loop repeat (length forms) collect (gensym "ARG")))
              (write
                (cond ((member op '(car cdr))
                       (list 'progn (list (if (eq op 'car) 'rplaca 'rplacd)
                                          (only-argument temps) store) store))
                      ((and (scope-p env)
                            (or (and (eq op 'slot-value) (= 2 (length temps)))
                                (and (= 1 (length temps)) (generic-at (list 'setf op) 2 nil))))
                       (list* *store-slot* (list 'quote op) store temps))
                      (t (error "No writer for ~S" op)))))
         (values temps forms (list store) write (cons op temps))))
      (t (error "Invalid place ~S" place)))))

(defun store-form (place value env &optional increment)
  (multiple-value-bind (temps forms stores write read) (place-expansion place env)
    (unless (and (= (length temps) (length forms)) stores
                 (every #'symbolp (append temps stores)))
      (error "Malformed place expansion"))
    (when (and increment (cdr stores)) (error "INCF needs one store"))
    (list 'let* (mapcar #'list temps forms)
          (list 'multiple-value-bind stores (if increment (list '+ read value) value) write))))

(defun expand-assignment (op args env)
  (if (eq op 'incf)
      (destructuring-bind (place &optional (delta 1)) args (store-form place delta env t))
      (progn
        (unless (evenp (length args)) (error "SETF expects pairs"))
        (cons 'progn (loop for (place rhs) on args by #'cddr
                           collect (store-form place rhs env))))))

(declaim (ftype function reader-functions))
(defun macro-functions ()
  (append (list (cons 'macroexpand #'expand-outer)
                (cons 'get-setf-expansion #'place-expansion)
                (cons 'rplaca #'rplaca) (cons 'rplacd #'rplacd)
                (cons *store-slot* #'store-slot))
          (reader-functions)))
