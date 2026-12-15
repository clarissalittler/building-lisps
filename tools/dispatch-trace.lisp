;; Each snapshot uses the same function object, instances and session.
(load "load.lisp")
(in-package #:building-lisps)
(let ((*package* (find-package :building-lisps.names)) (*print-pretty* nil)
      (session (new-session)))
  (run-file "target/strategies.lisp" session)
  (run-file "examples/inspect-methods.lisp" session)
  (flet ((ev (text) (run-source text session)))
    (dolist (step '(start first again install changed remove restored))
      (let ((answer
              (case step
                (start nil)
                (install (run-file "examples/install-fold.lisp" session) nil)
                (remove
                 (ev "(remove-method *simplifier*
                        (find-method *simplifier* nil
                          (list (find-class 'times-node) (find-class 'folding))))")
                 nil)
                (otherwise (ev "(funcall *simplifier* *tree* *policy*)")))))
        (format t "~A~C~S~C~S~C~S~%" step #\Tab
                (ev "(dispatch-counts *simplifier*)") #\Tab
                (ev "(explain-call *simplifier* (right-child *tree*) *policy*)") #\Tab
                answer)))))
