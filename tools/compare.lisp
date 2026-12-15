;; Supply paths to single-form programs that need no library.
(load "load.lisp")
(load "tools/probes.lisp")
(in-package #:building-lisps)

(dolist (path (rest sb-ext:*posix-argv*))
  (let ((text (with-open-file (in path)
                (with-output-to-string (out)
                  (loop for c = (read-char in nil) while c do (write-char c out))))))
    (format t "~&~A~%" path)
    (dolist (mode '(:base :flat :direct :tail))
      (multiple-value-bind (counts results) (probe text mode)
        (let ((*print-pretty* nil) (*package* (find-package :building-lisps.names)))
          (format t "~6A ~{~A ~D~^  ~}  results ~S~%" mode counts results))))))
