(in-package #:building-lisps)

;; Compare both transformed tree walks with the original guest program.
(let ((s (new-session)) (*package* (find-package :building-lisps.names)))
  (run-source *target-source* s)
  (dolist (text '("x" "0" "(+ 0 x)" "(* 1 (+ 0 x))" "(* (+ 1 2) (+ 3 4))"
                  "(+ (* 1 x) (* 2 3))" "(* (+ 0 (+ a b)) (* 1 2))"))
    (let ((tree (read-one text)))
      (dotimes (limit 5)
        (let ((expected (multiple-value-list
                         (run-source (format nil "(simplify '~A ~D)" text limit) s))))
          (check expected (multiple-value-list (simplify-cps tree limit)) text)
          (check expected (multiple-value-list (simplify-frames tree limit)) text))))))

;; Manufacture deep input in the host so the recursive reader has no work.
(let ((tree 42))
  (dotimes (i 50000) (setf tree (list '+ tree 0)))
  (check '(42 50000) (multiple-value-list (simplify-cps tree 50000)))
  (check '(42 50000) (multiple-value-list (simplify-frames tree 50000)))
  (check 42 (cps tree))
  (check 42 (cek tree)))

(dolist (stage '(:cps :cek))
  (flet ((verify (expected text)
           (check expected (evaluate-text stage text) (list stage text))))
    (verify 42 (file-text "examples/scope.lisp"))
    (verify '(1 2 2) "(let ((x 0)) (list (setq x 1) (setq x (+ x 1)) x))")
    (verify '(1 10) "(let ((x 10)) (let ((x 1) (y x)) (list x y)))")
    (verify 42 "(let ((call/cc +)) (call/cc 40 2))")
    (verify 42 "(let ((save call/cc)) (save (lambda (quit) (quit 42) (car 0))))")
    (verify 42 "(+ 2 (call/cc (lambda (k) (* 100 (k 40)))))")
    (verify 42 "((call/cc (lambda (k) (k +))) 40 2)")
    (verify 42 "(if (call/cc (lambda (k) (k nil))) (car 1) 42)")
    (verify 42 "(let ((n 0)) (setq n (call/cc (lambda (out) (out 42)))) n)")
    (verify '((1 30 4) (1 20 3) (1 10 2)) (file-text "examples/rewind.lisp"))
    (verify '((3 1) (2 2) (1 3)) (file-text "examples/search.lisp"))
    (verify 42 "(let ((down nil))
                  (setq down (lambda (n) (if (= n 0) 42 (down (- n 1)))))
                  (down 100000))")
    (verify nil "(progn)")
    (verify nil "((lambda ()))")
    (verify t "(eq + +)")
    (check t (functionp (evaluate-text stage "+")))
    (dolist (bad '("(call/cc)" "(call/cc + -)" "(call/cc (lambda (k) (k)))"
                   "(call/cc (lambda (k) (k 1 2)))"))
      (rejects stage bad "exactly one"))
    (rejects stage "(let ((x 1) (x 2)) x)" "Invalid binding")
    (rejects stage "(setq missing 1)" "Unbound")
    (rejects stage "((lambda (x) x))" "Expected 1")))

;; Invoke a continuation after both the receiver and driver have returned.
;; In particular, reversing a shared prefix destructively would break this.
(let* ((form (read-one "(let ((n 0))
                          (list 6 7 (call/cc (lambda (k) k)) (setq n (+ n 1))))"))
       (a (third (cps form))) (b (third (cek form))))
  (loop for x in '(10 20 30) for n from 2 do
    (check (list 6 7 x n) (resume-cps a x))
    (check (list 6 7 x n) (resume-cek b x)))
  (check :wrong (handler-case (resume-cek a 0) (error () :wrong)))
  (check :wrong (handler-case (resume-cps b 0) (error () :wrong))))

;; Explicit depth measurements for equivalent tail and non-tail programs.
(defun control-depth (rhs)
  (let* ((source (format nil "(let ((down nil))
                               (setq down (lambda (n) (if (= n 0) 0 ~A)))
                               (down 100))" rhs))
         (peak 0)
         (answer (run-cek (start-cek (read-one source))
                          (lambda (m) (setf peak (max peak (length (cek-k m))))))))
    (list answer peak)))

(check '(0 2) (control-depth "(down (- n 1))"))
(check '(100 102) (control-depth "(+ 1 (down (- n 1)))"))

;; Each active wind path node has identity. Shared ancestors stay active.
(flet ((verify (expected source)
         (check (host-read expected) (cek (read-one source)) source)))
  (verify "(leave second enter leave first enter)" (file-text "examples/wind.lisp"))
  (verify "42" "(dynamic-wind (lambda () 1) (lambda () 42) (lambda () 2))")
  (verify "(leave enter)"
          "(let ((log nil))
             (dynamic-wind (lambda () (setq log (cons 'enter log)))
                           (lambda () (call/cc (lambda (k) (k 42))))
                           (lambda () (setq log (cons 'leave log))))
             log)")
  (verify "(outside inside b a)"
          "(let ((log nil))
             (let ((note (lambda (x) (setq log (cons x log)))))
               (call/cc
                 (lambda (exit)
                   (dynamic-wind (lambda () (note 'a))
                     (lambda ()
                       (dynamic-wind (lambda () (note 'b)) (lambda () (exit 1))
                                     (lambda () (note 'inside))))
                     (lambda () (note 'outside)))))
               log))")
  (verify "(end out-a second in-a out-b in-b out-a first in-a start)"
          "(let ((log nil) (back nil) (again t))
             (let ((note (lambda (x) (setq log (cons x log)))))
               (dynamic-wind
                 (lambda () (note 'start))
                 (lambda ()
                   (dynamic-wind
                     (lambda () (note 'in-a))
                     (lambda () (note (call/cc (lambda (k) (setq back k) 'first))))
                     (lambda () (note 'out-a)))
                   (if again
                       (dynamic-wind (lambda () (note 'in-b))
                         (lambda () (setq again nil) (back 'second))
                         (lambda () (note 'out-b)))))
                 (lambda () (note 'end)))
               log))"))

;; Re-entry from outside the machine must run both before thunks again.
(let* ((form (read-one "(let ((n 0))
                         (list (dynamic-wind
                           (lambda () (setq n (+ n 1)))
                           (lambda ()
                             (dynamic-wind
                               (lambda () (setq n (* n 2)))
                               (lambda () (call/cc (lambda (k) k)))
                               (lambda () (setq n (+ n 1)))))
                           (lambda () (setq n (* n 3)))) n))"))
       (answer (cek form)) (k (first answer)))
  (check 9 (second answer))
  (check '(7 63) (resume-cek k 7))
  (check '(8 387) (resume-cek k 8)))
