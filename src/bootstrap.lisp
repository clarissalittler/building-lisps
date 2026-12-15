(in-package #:building-lisps)

(defparameter *bootstrap-files*
  '("bootstrap/read-guest.lisp" "bootstrap/eval-guest.lisp" "bootstrap/compile-guest.lisp"))

(defun bootstrap-text (path)
  (with-open-file (in path)
    (with-output-to-string (out)
      (loop for c = (read-char in nil) while c do (write-char c out)))))

(defun boot-name (name) (intern (string-upcase name) :building-lisps.names))

(defun boot-machine (policy &optional (capacity 65536))
  (let* ((s (new-heap-session :library nil :policy policy :capacity capacity))
         (heap (heap-session-arena s)))
    ;; Keep the final machine independent of Part XII's mutable pairs and C call.
    (setf (session-functions s)
          (remove-if (lambda (entry)
                       (member (car entry) (list 'rplaca 'rplacd (boot-name "foreign-abs"))))
                     (session-functions s)))
    (flet ((symbol-from-codes (codes)
             (boot-name (map 'string (lambda (w) (code-char (word-integer w)))
                             (list-words heap codes))))
           (fail (key) (error "Guest rejected ~S" key)))
      (push (cons (boot-name "intern-codes") #'symbol-from-codes) (session-functions s))
      (push (cons (boot-name "boot-fail") #'fail) (session-functions s)))
    s))

(defun boot-seed (&optional (policy :sweep))
  ;; The one step that requires the earlier reader and compiler.
  (let ((s (boot-machine policy)))
    (dolist (path *bootstrap-files* s) (heap-file path s))))

(defun boot-call (s name &rest args)
  ;; RUN-EXPANDER is our existing entry to a guest closure on unevaluated data.
  (run-expander s (lookup (boot-name name) (session-functions s)) args))

(defun boot-read (s text)
  (boot-call s "b-read" (map 'list #'char-code text)))

(defun boot-prepare (s text)
  (boot-call s "b-prepare" (boot-read s text) nil nil))

(defun boot-build (s)
  (loop for path in *bootstrap-files*
        append (boot-call s "b-compile" (boot-prepare s (bootstrap-text path)))))

(defun boot-load (s listings)
  (let ((answer nil))
    (dolist (data listings answer)
      (setf answer (run-heap-machine (start-heap-machine s (assemble-data data)))))))

(defun boot-install (listings policy)
  (let ((s (boot-machine policy)))
    (boot-load s listings)
    s))

(defun boot-execute (s forms &optional (mode :both))
  (flet ((interpret-program () (boot-call s "b-run" forms nil nil))
         (compile-program ()
           (let ((target (boot-machine (arena-policy (heap-session-arena s)) 2048)))
             (setf (arena-stress (heap-session-arena target)) t)
             (boot-load target (boot-call s "b-compile" forms)))))
    (ecase mode
      (:interpret (interpret-program))
      (:compile (compile-program))
      (:both (let ((a (interpret-program)) (b (compile-program)))
               (unless (equal a b) (error "Disagreement ~S vs ~S" a b))
               a)))))

(defun boot-program (s text &optional (mode :both))
  (boot-execute s (boot-prepare s text) mode))
