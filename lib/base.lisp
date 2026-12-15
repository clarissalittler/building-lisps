;; Loaded by the guest, after its primitives are installed.
(defun second (xs) (car (cdr xs)))
(defun third (xs) (car (cdr (cdr xs))))

(defmacro when (test &body body)
  `(if ,test (progn ,@body)))

(defmacro unless (test &body body)
  `(if ,test nil (progn ,@body)))

(defmacro and (&rest forms)
  (if (null forms)
      t
      (if (null (cdr forms))
          (car forms)
          `(if ,(car forms) (and ,@(cdr forms)) nil))))

(defmacro or (&rest forms)
  (if (null (cdr forms))
      (car forms)
      (let ((tmp (gensym)))
        `(let ((,tmp ,(car forms)))
           (if ,tmp ,tmp (or ,@(cdr forms)))))))

(defmacro cond (&rest clauses)
  (if clauses
      (let ((test (car (car clauses)))
            (body (cdr (car clauses)))
            (more (cdr clauses)))
        (if body
            `(if ,test (progn ,@body) (cond ,@more))
            `(or ,test (cond ,@more))))))
