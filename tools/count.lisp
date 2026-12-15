;; Run one machine per input form, sharing the definitions in one session.
;; Counts exclude the initial library load and compiler-time macro expansion.
(load "load.lisp")
(in-package #:building-lisps)

(defun measure-file (path)
  (let ((session (new-vm-session))
        (source (with-open-file (in path)
                  (with-output-to-string (out)
                    (loop for line = (read-line in nil) while line do (write-line line out)))))
        (cursor 0) (counts (make-hash-table)) (total 0) (peak 0) (results nil))
    (loop
      (multiple-value-bind (form next present) (read-next source cursor)
        (unless present (return))
        (setf cursor next)
        (let ((m (start-machine (compile-form form session) session)))
          (loop until (machine-done m) do
            (let* ((r (machine-registers m))
                   (op (decode (registers-code r) (registers-pc r))))
              (incf total)
              (incf (gethash op counts 0))
              (setf peak (max peak (length (machine-controls m))))
              (vm-step m)))
          (setf results (machine-results m)))))
    (format t "~&~A~%" path)
    (show-results results)
    (format t "~D instructions, ~D peak control records~%" total peak)
    (loop for entry across *opcodes* for op = (car entry)
          when (gethash op counts) do (format t "  ~A ~D~%" op (gethash op counts)))))

(dolist (path (rest sb-ext:*posix-argv*)) (measure-file path))
