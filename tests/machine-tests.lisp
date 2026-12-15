(in-package #:building-lisps)

;; The reader, syntax helpers and primitive functions are shared. No guest
;; execution here needs the tree evaluator or its control machinery.
(let* ((s (new-vm-session))
       (code (compile-one "(- 50 8)" s))
       (m (start-machine code s)))
  (check '(3 0 0 1 0 0 0 1 0 1 0 0 0 2 0 1 0 0 4 2 0 5 0 0)
         (coerce (chunk-bytes code) 'list))
  (dotimes (i 6) (vm-step m))
  (check 18 (registers-pc (machine-registers m)))
  (check '(8 50) (subseq (registers-stack (machine-registers m)) 0 2))
  (check '(42) (vm-step m))
  (check nil (machine-done m))
  (check 42 (run-machine m))
  (check t (machine-done m))
  (check 42 (run-machine (start-machine code s))))
(let ((code (chunk :test)))
  (let ((jump (emit code :jump)))
    (dotimes (i 300) (emit code :const i))
    (patch code jump)
    (emit code :const 42)
    (emit code :return)
    (check 903 (nth-value 1 (decode code jump)))
    (check 42 (run-machine (start-machine code (new-vm-session))))
    (check :overflow (handler-case (write-field code jump 65536)
                       (error () :overflow)))))

(let ((s (new-vm-session)))
  (vm-source "(defun caller () (later)) (defun later () 21)" s)
  (check 21 (vm-source "(caller)" s))
  (check 42 (vm-source "(defun later () 42) (caller)" s))
  (rejects :vm "(caller)" "Unbound")
  (check 9 (vm-source "(defmacro choose () 8) (flet ((choose () 9)) (choose))" s))
  (check 8 (vm-source "(choose)" s))
  (check 10 (vm-source "(defun choose () 10) (choose)" s))
  (check 42 (vm-source "(progn (defmacro plus-two (x) (list '+ x 2)) (plus-two 40))" s))
  (check 42 (vm-source "(let ((n 40)) (defun keep-n () (setq n (+ n 1))))
                        (keep-n) (keep-n)" s))
  (check 43 (vm-source "(keep-n)" s))
  (check 2 (vm-source "(defvar *k* 2) (defvar *k* (car 1)) *k*" s))
  (check :failed
         (handler-case
             (vm-source "(defvar *seen* 0)
                         (let ((*k* 9))
                           (unwind-protect (car 1) (setq *seen* *k*)))" s)
           (type-error () :failed)))
  (check '(2 9) (vm-source "(list *k* *seen*)" s))
  (check 7 (vm-source "(catch 'ok (unwind-protect (car 1) (throw 'ok 7)))" s))
  (check :stale (handler-case
                    (vm-source "(let ((quit (block done (lambda () (return-from done 1)))))
                                  (block done (funcall quit)))" s)
                  (control-error () :stale)))
  (check 42 (vm-source "(defmacro plus-g (expr)
                          (let ((tmp (gensym 0))) `(let ((,tmp 2)) (+ ,tmp ,expr))))
                        (let ((g0 40)) (plus-g g0))" s))
  ;; Global functions are looked up at execution, macros when compiled.
  (vm-source "(defmacro number-now () 5) (defun number-later () 6)" s)
  (let ((code (compile-one "(list (number-now) (number-later))" s)))
    (vm-source "(defmacro number-now () 7) (defun number-later () 8)" s)
    (check '(5 8) (run-machine (start-machine code s)))))

(dolist (source
          '("(funcall #'funcall #'list 1 2)"
            "(let ((x 1)) (apply #'values x '(2 3)))"
            "(multiple-value-list (catch 'out (unwind-protect (throw 'out (values)) 8)))"
            "(catch 'outer (unwind-protect (throw 'outer 8)
                            (catch 'inner (throw 'inner 7))))"
            "(list 1 (catch 'stop (+ 9 (throw 'stop 2))) 3)"
            "(block x (let ((k (lambda () (return-from x 2))))
                        (unwind-protect (funcall k) (return-from x 4))))"
            "(defparameter *v* 2)
             (defun dyn (*v* &optional (x *v*)) (values x *v*))
             (list (multiple-value-list (dyn 7)) *v*)"
            "(defun down (n)
               (if (= n 0) (return-from down (values 2 3)) (down (- n 1))))
             (down 5)"))
  (compare-program source))

;; Use only the machine for a deliberately deep, non-tail recursive call.
(check 30000 (vm-source "(labels ((down (n)
                                    (if (= n 0) 0 (+ 1 (down (- n 1))))))
                           (down 30000))"))
