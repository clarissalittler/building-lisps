(in-package #:building-lisps)

;; As in session-tests, the host sees only trusted examples. The VM
;; doesn't have the two dynamic stacks introduced by these chapters.
(defun compare-conditions (source)
  (let ((*package* (find-package :building-lisps.names)) (*read-eval* nil)
        (guest (multiple-value-list (run-source source))) (host nil))
    (with-input-from-string (in source)
      (loop for form = (read in nil in) until (eq form in)
            do (setf host (multiple-value-list (eval form)))))
    (check host guest source)
    (incf *comparisons*)
    (values-list guest)))

(dolist (source
          '("(let ((x :dynamic) (y :unbound)) (list x y `(:comma :splice)))"
            "(define-condition location-problem (error)
               ((site :initarg :site :reader problem-site)))
             (define-condition bad-leaf (location-problem)
               ((data :reader leaf-data :initarg :data)))
             (let ((c (make-condition 'bad-leaf :site nil :data 7)))
               (list (typep c 'condition) (typep c 'error) (typep c 'warning)
                     (typep c 'location-problem) (problem-site c) (leaf-data c)))"
            "(define-condition ping () ())
             (let ((seen nil))
               (handler-bind ((warning (lambda (w) (setq seen (cons (typep w 'warning) seen)))))
                 (handler-bind ((ping (lambda (e) (signal 'warning) (typep e 'ping)))
                                (warning (lambda (w) (setq seen (cons (typep w 'error) seen))))
                                (ping (lambda (e) (setq seen (cons (typep e 'ping) seen)))))
                   (signal 'ping)))
               seen)"
            "(handler-case (values) (:no-error () (values 1 2)))"
            "(handler-case (values 1 2))"
            "(handler-case (values) (error () 9))"
            "(handler-case (handler-case (error 'error) (error () (error 'error)))
               (error () (values 4 2)))"
            "(handler-case (handler-case 2 (error () 99)
                             (:no-error (x) (if (= x 2) (error 'error))))
               (error () 42))"
            "(restart-case (values 8 9) (stop () nil))"
            "(restart-case (invoke-restart 'stop 2 4 6)
               (stop (x &optional y &rest tail)
                 (values x y tail (find-restart 'stop))))"
            "(restart-bind ((again (lambda (x) (values x (+ x 1)))))
               (invoke-restart (find-restart 'again) 9))"
            "(restart-case (let ((outer (find-restart 'pick)))
                             (restart-case (invoke-restart outer 21) (pick (n) n)))
               (pick (n) (* 2 n)))"
            "(restart-case (restart-case (invoke-restart 'pick) (pick () (invoke-restart 'pick)))
               (pick () (values 5 6)))"
            "(restart-case (unwind-protect (invoke-restart 'old) (invoke-restart 'new))
               (old () 1) (new () 2))"))
  (compare-conditions source))

(let ((s (new-session)))
  (run-source "(define-condition only-here (error) ((x :initarg :x :reader read-x)))" s)
  (check 7 (run-source "(read-x (make-condition 'only-here :x 7))" s))
  (rejects :conditions "(make-condition 'only-here :x 7)" "Unknown condition")
  (run-source "(defvar *saved* nil)
               (restart-bind ((retry-here (lambda () 7)))
                 (setq *saved* (find-restart 'retry-here)))" s)
  (check nil (run-source "(restart-bind ((retry-here (lambda () 8)))
                            (find-restart *saved*))" s))
  (check t (handler-case (progn (run-source "(invoke-restart *saved*)" s) nil)
             (error (e) (not (null (search "No active restart" (princ-to-string e)))))))
  (check nil (run-source "(compute-restarts)" s)))

(rejects :conditions "(define-condition bad (unknown) ())" "Unknown condition parent")
(rejects :conditions "(make-condition 'error :typo 2)" "Unknown initarg")
(rejects :conditions "(handler-bind ((error (lambda (c) 9))) (error 'error))"
         "Unhandled guest condition")
(rejects :conditions "(invoke-restart 'gone)" "No active restart")
(rejects :conditions "(let ((:x 1)) :x)" "Invalid variable")
(rejects :conditions "(define-condition bad () ((x :initarg :x :reader bad-x)))
                      (bad-x (make-condition 'bad))" "Unbound slot")
(check t (handler-case (progn (run-source "(handler-case (car 1) (error () 7))") nil)
           (type-error () t)))

(defun recovery-program (source)
  (concatenate 'string *recovery-source* source))

(let ((runs (compare-conditions (recovery-program (file-text "examples/recovery.lisp")))))
  (check (host-read "(((+ x 6) 2) ((+ x (* 2 3)) 1) (nil abandoned))") (mapcar #'first runs))
  (dolist (run runs)
    (check (host-read "((* 2 3) (* 1 x) (+ (* 1 x) (* 2 3)))") (second run))))

(check (host-read "(10 3)")
       (compare-conditions
        (recovery-program
         "(handler-bind ((budget-empty (lambda (c) (when (typep c 'budget-empty)
                                                     (invoke-restart 'add-budget 1)))))
            (multiple-value-list (recover-tree '(+ (* 1 4) (* 2 3)) 0)))")))
(check (host-read "(((+ (* 1 x) (* 2 3)) 0) ((* 1 x) (+ (* 1 x) (* 2 3))))")
       (compare-conditions
        (recovery-program
         "(handler-bind ((budget-empty (lambda (c) (when (typep c 'budget-empty)
                                                     (invoke-restart 'return-partial)))))
            (trial '(+ (* 1 x) (* 2 3)) 0))")))

;; Drive the actual command reader. A bad command must leave the stop intact.
(dolist (choice '(("(add-budget 1)" "((+ x 6) 2)")
                  ("(return-partial)" "((+ x (* 2 3)) 1)")
                  ("(abandon)" "(nil abandoned)")))
  (let ((*guest-debugger* #'debug-notice) (result nil))
    (with-input-from-string (*standard-input*
                             (format nil "where~%bindings~%restarts~%(oops)~%(add-budget)~%~A~%"
                                     (first choice)))
      (let ((output (with-output-to-string (*standard-output*)
                      (setf result (run-source (recovery-program
                                                "(trial '(+ (* 1 x) (* 2 3)) 1)"))))))
        (check (host-read (second choice)) (first result))
        (dolist (piece '("BUDGET-EMPTY" "ASK (* 2 3) 6" "*REMAINING* = 0"
                         "ADD-BUDGET N" "Unknown restart" "Wrong argument count"))
          (check t (not (null (search piece output))) output))))))

;; Run the last lab through the prompt. The handler pays for the first
;; rewrite. The next two requests must stop on different nodes.
(let* ((commands
         (format nil "(handler-bind ((budget-empty (lambda (c)
                       (when (eql (proposed-value c) 4) (invoke-restart 'add-budget 1)))))
                       (trial '(+ (* 1 4) (* 2 3)) 0))~%
                       (add-budget 1)~%(add-budget 1)~%
                       (trial '(+ 0 x) 0)~%quit~%
                       (list *remaining* (compute-restarts))~%"))
       (diagnostic (make-string-output-stream))
       (output
         (with-input-from-string (*standard-input* commands)
           (let ((*error-output* diagnostic))
             (with-output-to-string (*standard-output*)
               (debug-repl "target/recover.lisp"))))))
  (check nil (search "PROPOSAL=4" output))
  (let ((first (search "NODE=(* 2 3) PROPOSAL=6" output))
        (second (search "NODE=(+ 4 6) PROPOSAL=10" output))
        (result (search "((10 3)" output)))
    (check t (and first second result (< first second result)) output))
  (check t (not (null (search "Left guest debugger" (get-output-stream-string diagnostic)))))
  (check t (not (null (search "(0 NIL)" output))) output))
