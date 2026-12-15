(eval-when (:compile-toplevel :execute)
  (set-macro-character #\@
    (lambda (input ch)
      (list 'quote (read input t nil t))))
  (defun build-label (name)
    (list 'list (list 'quote name) 42)))

(defmacro label-for (name) (build-label name))

(eval-when (:load-toplevel :execute)
  (defparameter *message* @ready))

(list *message* (label-for answer))
