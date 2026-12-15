(in-package #:building-lisps)

;; Give each trusted SBCL program its own classes and generic functions.
;; Normalize result symbols only, so two packages can compare tree results.
(defun compare-objects (source)
  (let* ((guest (multiple-value-list (run-source source)))
         (package (make-package (symbol-name (gensym "CLOS-TEST-")) :use '(:cl)))
         (*read-eval* nil) (host nil))
    (unwind-protect
         (let ((*package* package))
           (with-input-from-string (in source)
             (loop for form = (read in nil in) until (eq form in)
                   do (setf host (multiple-value-list (eval form)))))
           (labels ((normalize (x)
                      (cond ((consp x) (cons (normalize (car x)) (normalize (cdr x))))
                            ((and (symbolp x) (eq (symbol-package x) package))
                             (intern (symbol-name x) :building-lisps.names))
                            (t x))))
             (check (normalize host) guest source)))
      (delete-package package))
    (incf *comparisons*)
    (values-list guest)))

(dolist (program
          '("(defclass a () ((v :initform 7 :reader field-of :initarg :a)))
             (defclass b (a) ((v :initform nil :initarg :b)))
             (list (field-of (make-instance 'b))
                   (field-of (make-instance 'b :a 1 :b 2))
                   (field-of (make-instance 'b :b 2 :a 1)))"
            "(let ((count 0))
               (defclass seed () ((n :initform (setq count (+ count 1)) :reader n-of)))
               (list (n-of (make-instance 'seed)) (n-of (make-instance 'seed)) count))"
            "(defclass box () ((v :accessor amount :initarg :v)))
             (let ((b (make-instance 'box :v nil)) (n 0))
               (list (slot-boundp b 'v)
                     (setf (amount (progn (setq n (+ 1 n)) b)) (+ n 8))
                     (amount b) n
                     (slot-boundp (slot-makunbound b 'v) 'v)))"
            "(defclass triple () ((n :initarg :n :accessor quantity)))
             (defmethod initialize-instance :after ((x triple) &rest options)
               (when options (setf (quantity x) (* 3 (quantity x)))))
             (quantity (make-instance 'triple :n 14))"
            "(defclass a () ()) (defclass b () ())
             (defclass c (a) ()) (defclass d (b) ()) (defclass e (c d) ())
             (defmethod rank ((x a)) 'a) (defmethod rank ((x d)) 'd)
             (rank (make-instance 'e))"
            "(defgeneric cross (x y) (:argument-precedence-order y x))
             (defmethod cross ((x integer) y) 'left)
             (defmethod cross (x (y integer)) 'right)
             (cross 3 4)"
            "(defmethod amount ((x integer)) x)
             (defmethod amount ((x (eql 0))) (+ 42 (call-next-method)))
             (list (amount 7) (amount 0) (amount 7))"
            "(defmethod outer ((x number)) x)
             (defmethod outer ((x integer)) (setq x 9) (list x (call-next-method)))
             (outer 5)"
            "(defmethod helper-call ((f function)) (funcall f))
             (defmethod nest ((x number)) (+ x 7))
             (defmethod nest ((x integer)) (helper-call (lambda () (call-next-method))))
             (nest 35)"
            "(defmethod ret ((x number)) (values x 2))
             (defmethod ret ((x integer)) (call-next-method (+ x 1)))
             (defmethod ret :after ((x number)) (values 7 8 9))
             (ret 4)"
            "(defmethod none ((x integer)) (values))
             (defmethod none :after ((x integer)) 2)
             (none 3)"
            "(defmethod pick ((x integer)) x)
             (defmethod pick :around ((x integer)) (if (= x 0) 9 (call-next-method)))
             (list (pick 0) (pick 4))"
            "(defparameter *log* nil)
             (defmethod skip ((x integer)) (throw 'out x))
             (defmethod skip :after ((x integer)) (setq *log* t))
             (list (catch 'out (skip 7)) *log*)"
            "(define-condition question () ((n :initarg :n :reader measure-it)))
             (defclass answer () ((n :initarg :n :reader measure-it)))
             (defmethod both ((c condition) (a answer)) (+ (measure-it c) (measure-it a)))
             (both (make-condition 'question :n 40) (make-instance 'answer :n 2))"))
  (compare-objects program))

(rejects :clos "(defclass a () ()) (defclass b () ())
                (defclass c (a b) ()) (defclass d (b a) ()) (defclass e (c d) ())"
         "Inconsistent superclass order")
(rejects :clos "(defclass a () (x x))" "Duplicate slot")
(rejects :clos "(defclass a () ()) (make-instance 'a :extra nil)" "Unknown initarg")
(rejects :clos "(defclass a () (x)) (slot-value (make-instance 'a) 'x)" "Unbound slot")
(rejects :clos "(defgeneric f (x)) (defmethod f (x y) x)" "Incompatible generic")
(rejects :clos "(defgeneric f (x)) (f 1)" "No applicable method")
(rejects :clos "(defmethod f :after (x) x) (f 1)" "No primary method")
(rejects :clos "(defmethod f (x) (call-next-method)) (f 1)" "No next method")
(rejects :clos "(defmethod f (x) x) (defmethod f ((x integer)) (call-next-method 'a)) (f 1)"
         "Changed applicable methods")
(rejects :clos "(defmethod f (x) x) (f)" "Wrong argument count")
(rejects :clos "(defgeneric f (x y) (:argument-precedence-order x x))" "Invalid argument")
(rejects :clos "(defclass shared () ()) (defclass shared () ())" "already defined")

(let ((s (new-session)))
  (flet ((ev (text) (run-source text s)))
    (ev "(defclass a () ()) (defmethod dispatch ((x integer)) (+ 1 x))
         (defparameter *fn* #'dispatch)")
    (check nil (run-source "(find-class 'a nil)"))
    (check '(2 4 (1 1 1)) (ev "(list (dispatch 1) (funcall *fn* 3) (dispatch-counts *fn*))"))
    (ev "(defmethod dispatch ((x integer)) (* 2 x))")
    (check '(1 1 0) (ev "(dispatch-counts *fn*)"))
    (check 6 (ev "(funcall *fn* 3)"))
    (ev "(defmethod dispatch ((x (eql 3))) 99)")
    (check '(8 99 10 (1 5 0))
           (ev "(list (dispatch 4) (dispatch 3) (dispatch 5) (dispatch-counts *fn*))"))
    (ev "(defmethod dispatch ((x (eql 3))) 98)")
    (check 98 (ev "(dispatch 3)"))
    (check 2 (length (ev "(generic-function-methods *fn*)")))))

(let* ((install (file-text "examples/install-fold.lisp"))
       (call "(funcall *simplifier* *tree* *policy*)")
       (drop "(remove-method *simplifier* (find-method *simplifier* nil
                 (list (find-class 'times-node) (find-class 'folding))))")
       (source (format nil "~A~%(defparameter *old* ~A)~%~A~%(defparameter *new* ~A)~%~A~%
                           (list *old* *new* ~A)" *strategy-source* call install call drop call)))
  (check (host-read "((+ x (* 2 3)) (+ x 6) (+ x (* 2 3)))") (compare-objects source))
  (let ((s (new-session)))
    (run-source *strategy-source* s)
    (check (host-read "((times-node tidy) (binary-node strategy) (t strategy))")
           (run-file "examples/inspect-methods.lisp" s))
    (run-source call s)
    (run-source call s)
    (check '(10 4 4) (run-source "(dispatch-counts *simplifier*)" s))
    (run-source install s)
    (check '(10 4 0) (run-source "(dispatch-counts *simplifier*)" s))
    (check (host-read "((times-node folding) (times-node tidy) (binary-node strategy) (t strategy))")
           (run-source "(explain-call *simplifier* (right-child *tree*) *policy*)" s))))

;; Changing argument order and adding an :AROUND method both affect a
;; live function object even though the classes of its arguments stay put.
(let ((s (new-session)))
  (flet ((ev (text) (run-source text s)))
    (ev "(defgeneric pick-one (a b))
         (defmethod pick-one ((x integer) y) x)
         (defmethod pick-one (x (y integer)) y)
         (defparameter *saved-pick* #'pick-one)")
    (check '(4 4 (1 1 1))
           (ev "(list (pick-one 4 9) (pick-one 4 9) (dispatch-counts *saved-pick*))"))
    (ev "(defgeneric pick-one (x y) (:argument-precedence-order y x))")
    (check '(1 1 0) (ev "(dispatch-counts *saved-pick*)"))
    (check 9 (ev "(funcall *saved-pick* 4 9)"))
    (ev "(defmethod pick-one :around (x y) (+ (call-next-method) (call-next-method)))")
    (check 18 (ev "(funcall *saved-pick* 4 9)"))
    (ev "(remove-method *saved-pick*
           (find-method *saved-pick* '(:around) (list (find-class t) (find-class t))))")
    (check 9 (ev "(funcall *saved-pick* 4 9)"))
    (check '(1 4 1) (ev "(dispatch-counts *saved-pick*)"))))

;; Only local orders constrain subclasses. A previous tie can be reversed.
(let ((source "(defclass a () ()) (defclass b () ())
               (defclass c (a) ()) (defclass d (b) ())
               (defclass e (c d) ()) (defclass f (d a) ())
               (defclass g (e f) ())
               (defmethod rank-node ((x a)) 'a)
               (defmethod rank-node ((x d)) 'd)
               (list (rank-node (make-instance 'e)) (rank-node (make-instance 'g)))"))
  (check (host-read "(a d)") (compare-objects source)))

;; Failure during class preparation should publish neither class nor readers.
(let ((s (new-session)))
  (check t (handler-case
               (progn (run-source "(defclass unfinished ()
                                     ((a :reader fresh-reader) (b :reader car)))" s) nil)
             (error () t)))
  (check nil (run-source "(find-class 'unfinished nil)" s))
  (check nil (assoc (read-one "fresh-reader") (session-functions s))))
