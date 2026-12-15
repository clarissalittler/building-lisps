;; Vary only the two caller bindings, then execute the five implementations.
(load "load.lisp")
(in-package #:building-lisps)

(defun sample-source (name tmp credit)
  (with-open-file (in (format nil "examples/~A.lisp" name))
    (let ((text (with-output-to-string (out)
                  (loop for line = (read-line in nil) while line do (write-line line out)))))
      (flet ((replace-once (old new)
               (let ((at (search old text)))
                 (assert (and at (not (search old text :start2 (1+ at)))))
                 (setf text (concatenate 'string (subseq text 0 at) new
                                         (subseq text (+ at (length old))))))))
        (replace-once "(tmp 2)" (format nil "(tmp ~D)" tmp))
        (replace-once "(+ x 100)" (format nil "(+ x ~D)" credit))
        text))))

(let ((*package* (find-package :building-lisps.names)) (*print-pretty* nil))
  (dolist (tmp '(2 10 39))
    (dolist (credit '(100 1 -1))
      (let* ((session (new-session))
             (answers (run-source (sample-source "capture" tmp credit) session)))
        (loop for name in '("raw" "fresh" "global-credit") for answer in answers do
          (let ((*gensym-counter* 0))
            (format t "~D ~D ~A ~D~C~S~%" tmp credit name answer #\Tab
                    (run-source (format nil "(macroexpand-1 '(~A tmp))" name) session))))
        (dolist (name '("sealed" "hygiene"))
          (let* ((code (syntax-source (sample-source name tmp credit) t))
                 (body (third (second (third code)))))
            (format t "~D ~D ~A ~D~C~S~%" tmp credit name (lisp-1 code) #\Tab body)))))))
