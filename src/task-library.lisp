(in-package #:building-lisps)

(defparameter *task-files*
  (loop for name in '("coroutines" "queues" "scheduling")
        collect (merge-pathnames (format nil "../lib/~A.lisp" name) *load-truename*)))

(defun task-env (&optional observe)
  (let ((env (acons (read-one "observe") observe
                    (acons (read-one "bad-request")
                           (lambda (request) (error "Unknown task request ~S" request))
                           (effect-env)))))
    (dolist (path *task-files* env)
      (let ((text (with-open-file (in path)
                    (with-output-to-string (out)
                      (loop for c = (read-char in nil) while c do (write-char c out))))))
        (dolist (definition (read-one text))
          (destructuring-bind (name init) definition
            (push (cons name (cek init env)) env)))))))

(defun tasks (form &optional observe)
  (cek form (task-env observe)))

(export '(tasks task-env))
