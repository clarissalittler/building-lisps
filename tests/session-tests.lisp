(in-package #:building-lisps)

;; Keep the host oracle on a fixed set of trusted programs. Compare all values.
(defun compare-program (source)
  (let ((guest (multiple-value-list (run-source source)))
        (*package* (find-package :building-lisps.names))
        (*read-eval* nil)
        (host nil))
    (with-input-from-string (in source)
      (loop for form = (read in nil in) until (eq form in)
            do (setf host (multiple-value-list (eval form)))))
    (check host guest source)
    (check guest (multiple-value-list (vm-source source)) source)
    (dolist (policy '(:sweep :copy))
      (dolist (mode '(:base :flat :direct :tail))
        (let ((s (new-heap-session :policy policy :mode mode :stress t)))
          (check guest (multiple-value-list (heap-source source s)) (list mode policy source)))))
    (incf *comparisons*)
    (values-list guest)))

(let ((s (new-session)))
  (check nil (run-source "nil" s))
  (check '(nil 3 t) (multiple-value-list (read-next "nil 42")))
  (check '(nil 3 nil) (multiple-value-list (read-next ";hi")))
  (check nil (multiple-value-list (run-source " ;empty" s)))
  (run-source "(defun caller () (later)) (defun later () 21)" s)
  (check 21 (run-source "(caller)" s))
  (run-source "(defun later () 42)" s)
  (check 42 (run-source "(caller)" s))
  (rejects :cl "(caller)" "Unbound")
  (check 42 (run-source "(let ((n 40)) (defun keep-n () (setq n (+ n 1))))
                         (keep-n) (keep-n)" s))
  (check 43 (run-source "(keep-n)" s))
  (check 7 (run-source "(defmacro hide () 8) (flet ((hide () 7)) (hide))" s))
  (check 8 (run-source "(hide)" s))
  (check 9 (run-source "(defun hide () 9) (hide)" s))
  (check 13 (run-source "(defmacro hide () 13) (hide)" s))
  (check 2 (run-source "(defvar *k* 2) (defvar *k* (car 1)) *k*" s))
  (check t (handler-case (progn (run-source "(let ((*k* 9)) (car 1))" s) nil)
             (type-error () t)))
  (check 2 (run-source "*k*" s))
  (check 8 (run-source "(defparameter *k* 8) *k*" s)))

(check t (handler-case
             (progn (run-source "(let ((quit (block done (lambda () (return-from done 1)))))
                                   (block done (funcall quit)))")
                    nil)
           (control-error () t)))
(check 42 (run-source "(defmacro plus-g (expr)
                        (let ((temp (gensym 0)))
                          `(let ((,temp 2)) (+ ,temp ,expr))))
                       (let ((g0 40)) (plus-g g0))"))
(check t (handler-case (progn (run-source "(list 1") nil)
           (incomplete-input () t)))

(dolist (program
          '("(let ((a 0) (b 1)) (setq a b b (+ a 2)) (list a b))"
            "(setq)"
            "(let* ((a 40) (b (lambda () a)) (a 2)) (+ (funcall b) a))"
            "(let ((n 0))
               (flet ((probe (&optional (x (setq n (+ n 1)) p) &rest xs)
                        (list x p xs n)))
                 (list (probe nil) (probe) (probe 9 8 7))))"
            "((lambda (a &optional (b (+ a 1) p) (c (list b p))) c) 4)"
            "(apply #'list 1 2 '(3 4))"
            "(apply (lambda (x &rest r) (cons x r)) 1 '(2 3))"
            "(let ((xs '(b c))) `(a ,@xs ,(+ 1 2) . z))"
            "(defmacro run-twice (&body xs) `(progn ,@xs ,@xs))
             (let ((k 0)) (run-twice (setq k (+ k 1))) k)"
            "(defmacro just-if (pred x) `(if ,pred ,x))
             (macroexpand-1 '(just-if ok missing))"
            "(macroexpand-1 '(list 1 2))"
            "(let ((n 0)) (list (or (setq n (+ n 1)) (car 17)) n))"
            "(list (and) (or) (cond) (unless t (car 17)) (when nil (car 17)))"
            "(cond ((values 17 18)))"
            "(and 1 (values 2 3))"
            "(or (values 4 5) 6)"
            "(or nil (values 4 5))"
            "(defparameter *scale* 2)
             (defun scaled (n) (* *scale* n))
             (list (let ((*scale* 7)) (scaled 6)) (scaled 6))"
            "(flet ((see () (declare (special local-x)) local-x))
               (let ((local-x 42)) (declare (special local-x)) (see)))"
            "(let ((v 7)) (declare (special v)) (let ((v 5)) v))"
            "(let ((x 1)) (let ((x 2) (y x)) (list x y)))"
            "(let ((x 1)) (let* ((x (+ x 1)) (y x)) (list x y)))"
            "(defvar *flag* 1) (defvar *flag* 2) *flag*"
            "(values)" "(values nil)" "(values 1 2 3)"
            "(if t (progn 0 (values 1 2)) nil)"
            "(multiple-value-bind (x y z) (values 1 2) (list x y z))"
            "(multiple-value-bind (x) (values 1 2) x)"
            "(list (values) (values 4 5))"
            "(let ((k 0)) (list (setq k (values 8 9)) k))"
            "(block out (let ((f (lambda () (return-from out (values 1 2)))))
                          (block out (funcall f)) 7))"
            "(labels ((exit-early () (return-from exit-early 7) 8)) (exit-early))"
            "(catch 'exit (throw 'exit (values 1 2)))"
            "(catch 'exit (catch 'exit (throw 'exit 1)) 2)"
            "(unwind-protect (values 3 4) (values 5 6))"
            "(catch 'out (unwind-protect (throw 'out 1) (throw 'out 2)))"
            "(defvar *depth* 0)
             (let ((log nil))
               (list (multiple-value-list
                      (catch 'done
                        (unwind-protect
                            (let ((*depth* 1))
                              (unwind-protect (throw 'done (values 4 5))
                                (setq log (cons *depth* log))))
                          (setq log (cons *depth* log)))))
                     log *depth*))"))
  (compare-program program))

(dolist (file '("parity" "counter" "tower"))
  (compare-program (file-text (format nil "examples/~A.lisp" file))))

(dolist (case '(("(let ((x 1) (x 2)) x)" "Duplicate")
                ("(setq a)" "pairs") ("((lambda (x) x))" "Missing argument")
                ("((lambda () 1) 2)" "Too many")
                ("(defun bad (&rest) nil)" "Missing rest")
                ("(defun bad (x &optional x) x)" "Repeated")
                ("(defun bad (&body xs) xs)" "marker")
                ("(defun bad (&key a) a)" "marker")
                ("(apply #'+ 2)" "final list")
                ("(defvar *empty*) *empty*" "Unbound")
                ("(return-from outside 1)" "Unbound")
                ("(throw 'missing 1)" "Unbound")
                (",x" "Comma") ("`,@x" "Splice") ("`(`x)" "backquote")
                ("#.(+ 1 2)" "after #")))
  (apply #'rejects :cl case)
  (apply #'rejects :vm case)
  (apply #'rejects :heap case)
  (apply #'rejects :opt case))

;; A complete prefix followed by half a form must only execute once.
(let ((out (make-string-output-stream)) (err (make-string-output-stream)))
  (with-input-from-string (*standard-input*
                             (format nil "(defvar *n* 0) (setq *n* (+ *n* 1)) (+~%*n* 40)~%(bad) (values 8 9)~%"))
    (let ((*standard-output* out) (*error-output* err)) (repl)))
  (let ((text (get-output-stream-string out)))
    (check t (and (search "... 41" text) (search (format nil "8~%9") text) t) text))
  (check t (and (search "Unbound" (get-output-stream-string err)) t)))
