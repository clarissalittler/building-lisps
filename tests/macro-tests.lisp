(in-package #:building-lisps)

(defun compare-macros (source)
  ;; Use the fresh host package and result normalization from Part X.
  (let ((results (multiple-value-list (compare-objects source))))
    (check results (multiple-value-list (vm-source source)) source)
    (check results (multiple-value-list (load-unit (compile-unit source))) source)
    (values-list results)))

(check '((40 . 2) 2) (compare-macros (file-text "examples/swap.lisp")))
(check '(178 141 42) (compare-macros (file-text "examples/capture.lisp")))
(check (host-read "(42 (42 . 7) (delta which pair))")
       (compare-macros (file-text "examples/place.lisp")))
(dolist (file '("examples/sealed.lisp" "examples/hygiene.lisp"))
  (check 42 (syntax-source (file-text file))))

;; Check identity rather than just comparing the spelling of the expansion.
(let* ((expanded (syntax-source (file-text "examples/hygiene.lisp") t))
       (outer (caar (second expanded)))
       (caller (second (third expanded)))
       (input (first (second (second caller))))
       (inner (third caller))
       (temp (caar (second inner)))
       (call (third inner)))
  (check t (eq outer (first call)))
  (check t (eq input (third (second call))))
  (check t (eq temp (second (second call))))
  (check nil (eq input temp)))

(flet ((trial (expected text) (check (host-read expected) (syntax-source text) text)))
  (trial "(7 42)"
    "(let ((it 7))
       (let-syntax
         ((closed (sc-macro-transformer
                   (lambda (f use def)
                     (list 'let '((it 42)) (make-syntactic-closure use nil (second f))))))
          (open (sc-macro-transformer
                 (lambda (f use def)
                   (list 'let '((it 42)) (make-syntactic-closure use '(it) (second f)))))))
         (list (closed it) (open it))))")
  (trial "(t nil)"
    "(let-syntax ((test (syntax-rules (stop) ((_ stop) t) ((_ x) nil))))
       (list (test stop) (let ((stop 1)) (test stop))))")
  (trial "(nil (1 2 3))"
    "(let-syntax ((bag (syntax-rules () ((_ x ...) (list x ...)))))
       (list (bag) (bag 1 2 3)))")
  (trial "42"
    "(let-syntax ((bind (syntax-rules () ((_ ((x v) ...) b) (let ((x v) ...) b)))))
       (bind ((a 40) (b 2)) (+ a b)))")
  (trial "(2 3)"
    "(let-syntax ((wrap (syntax-rules () ((_ x) (let ((n 1)) (+ n x))))))
       (let-syntax ((both (syntax-rules () ((_ x y) (list (wrap x) (wrap y))))))
         (let ((n 2) (wrap 7)) (both 1 n))))")
  (trial "(a b)"
    "(let-syntax ((q (syntax-rules () ((_ x) '(x b))))) (let ((a 20)) (q a)))")
  (trial "42"
    "(let-syntax ((first-true (syntax-rules () ((_ x y) (if x x y)))))
       (let ((if (lambda (a b c) c))) (first-true 42 9)))"))
(rejects :syntax "(let-syntax ((m (syntax-rules () ((_ x x) x)))) (m 1 1))" "Duplicate pattern")
(rejects :syntax "(let-syntax ((m (syntax-rules () ((_ x ...) x)))) (m 1 2))" "Missing ellipsis")
(rejects :syntax "(let-syntax ((m (syntax-rules () ((_ (x ...) (y ...)) (list (list x y) ...)))))
                    (m (1) (2 3)))" "Unequal repetition")
(rejects :syntax "(let-syntax ((m (syntax-rules () ((_ ((x ...) ...)) x)))) (m ((1))))" "Nested repetition")
(rejects :syntax "(let-syntax ((m (syntax-rules () ((_ 0) 7)))) (m 8))" "No syntax rule")
(rejects :one "(list x ...)" "lone dot")

(dolist (source
          '("(macrolet ((peek-form (x &environment e) (list 'quote (macroexpand-1 x e))))
              (symbol-macrolet ((a (+ 3 4)))
                (list (peek-form a) (let ((a 2)) (peek-form a)))))"
            "(defmacro add-something (x) (list '+ 1 x))
             (macrolet ((add-something (x) (list '+ 2 x)))
               (list (add-something 40)
                 (flet ((add-something (x) (+ 3 x))) (add-something 40))))"
            "(let ((cell (list 0)))
               (symbol-macrolet ((x (car cell)))
                 (setq x 41) (incf x) (list x cell (let ((x 0)) x))))"
            "(defmacro part (x) (list 'car x))
             (let ((x (list 4))) (setf (part x) 7) x)"
            "(define-setf-expander head-place (x &environment env)
               (get-setf-expansion (list 'car x) env))
             (let ((x (list 0))) (setf (head-place x) 42) x)"
            "(defun step-up (x) (+ x 1))
             (define-compiler-macro step-up (&whole all x)
               (if (integerp x) (+ x 1) all))
             (let ((x 41)) (list (step-up 6) (step-up x)
                                   (flet ((step-up (n) (* 2 n))) (step-up 4))))"))
  (compare-macros source))

;; Check the actual bytecode rather than inferring optimization from the result.
(let ((s (new-vm-session)))
  (vm-source "(defun step-up (x) (+ x 1))
              (define-compiler-macro step-up (&whole all x)
                (if (integerp x) (+ x 1) all))" s)
  (flet ((instructions (text)
           (let ((code (compile-one text s)))
             (loop for pc from 0 below (here code) by 3 collect (decode code pc)))))
    (check '(:const :return) (instructions "(step-up 41)"))
    (check t (not (null (member :call (instructions "(step-up (+ 1 2))")))))))

;; CLOS stays on the interpreter branch. Expand a macro into a slot place.
(check 42 (run-source
 "(defclass gauge () ((n :initform 41 :accessor reading)))
  (defparameter *g* (make-instance 'gauge))
  (defmacro current-reading () '(reading *g*))
  (incf (current-reading))"))

(let* ((source (file-text "examples/phase-demo.lisp"))
       (expected (host-read "(ready (answer 42))"))
       (compiler (new-vm-session)) (runtime (new-vm-session))
       (unit (compile-unit source compiler)))
  (check expected (run-source source))
  (check expected (vm-source source))
  (check expected (load-unit unit runtime))
  (check expected (load-unit unit))
  (check nil (gethash #\@ (session-readers runtime)))
  (check nil (assoc (read-one "build-label") (session-functions runtime)))
  (check nil (assoc (read-one "*message*") (session-specials compiler))))
(rejects :macros "@ready" "Unsupported token")
(rejects :unit "(defun needed () 1) (defmacro m () (needed)) (m)" "Unbound")
(check '(7 8)
       (load-unit (compile-unit
         "(eval-when (:compile-toplevel) (defparameter *at-build* 7))
          (eval-when (:load-toplevel) (defparameter *at-load* 8))
          (defmacro saved () *at-build*)
          (list (saved) *at-load*)")))

;; Load-time opt-in. A fresh piece of source can now use both definitions.
(let* ((original (file-text "examples/phase-demo.lisp"))
       (at (search ":compile-toplevel" original))
       (source (concatenate 'string (subseq original 0 at) ":load-toplevel " (subseq original at)))
       (runtime (new-vm-session)))
  (check (host-read "(ready (answer 42))") (load-unit (compile-unit source) runtime))
  (check (host-read "(again (another 42))") (vm-source "(list @again (label-for another))" runtime)))

;; A nested LET hides the alias for its body, then exposes it again.
(check (host-read "(42 7 42)")
       (compare-macros
        "(symbol-macrolet ((x 42))
           (list x (let ((x 7)) (macrolet ((id (arg) arg)) (id x))) x))"))
(check (host-read "(1 2 1)")
       (compare-macros
        "(macrolet ((m () 1))
           (list (m) (macrolet ((m () 2)) (m)) (m)))"))
(check (host-read "((1 . 2) 2)")
       (compare-macros
        "(define-setf-expander both (cell)
           (let ((p (gensym)) (a (gensym)) (b (gensym)))
             (values (list p) (list cell) (list a b)
                     `(progn (rplaca ,p ,a) (rplacd ,p ,b) (values ,a ,b))
                     `(values (car ,p) (cdr ,p)))))
         (let ((x (cons nil nil)))
           (multiple-value-bind (a b) (setf (both x) (values 1 2))
             (list x b)))"))
