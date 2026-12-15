;; Snapshot the ready queue after each scheduler decision. The guest
;; calls OBSERVE only when the driver provides the procedure.
(load "load.lisp")
(in-package #:building-lisps)

(let ((*package* (find-package :building-lisps.names))
      (*print-pretty* nil)
      (source (with-output-to-string (out)
                (loop for c = (read-char *standard-input* nil) while c do (write-char c out)))))
  (let ((result
          (tasks (read-one source)
                 (lambda (name action data ready waiting)
                   (format t "~A~C~A~C~S~C~S~C~D~%"
                           name #\Tab action #\Tab data #\Tab (mapcar #'car ready) #\Tab waiting)))))
    (format t "~A~C~D~%" (first result) #\Tab (second result))))
