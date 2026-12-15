(in-package #:building-lisps)

;; This restricted stream permits only recursive reading, during a hook.
(defstruct input-port next)

(defun read-hook (fn char next)
  (let ((port (make-input-port :next next)))
    (unwind-protect
         (if (compiled-procedure-p fn)
             (run-expander *session* fn (list port char))
             (invoke fn port char))
      (setf (input-port-next port) nil))))

(defun guest-read (port &optional (errorp t) eof recursive)
  (declare (ignore eof))
  (unless (and errorp recursive (input-port-next port))
    (error "Expected a live recursive reader"))
  (funcall (input-port-next port)))

(defun set-reader (char fn)
  (unless (find char "@~^") (error "Choose @, ~~ or ^"))
  (setf (gethash char (session-readers *session*)) fn)
  t)

(defun reader-functions ()
  (list (cons 'read #'guest-read) (cons 'set-macro-character #'set-reader)))

;; An in-memory compilation unit consists of loadable top-level chunks.
;; The compiler session is deliberately different from the loading session.
(defun compile-unit (source &optional (compiler (new-vm-session)))
  (let ((*session* compiler) (cursor 0) (chunks nil))
    (labels ((process (form now)
               (let ((op (and (consp form) (car form))))
                 (case op
                   (progn (dolist (part (cdr form)) (process part now)))
                   (eval-when
                    (let* ((times (second form))
                           (compilep (or (member :compile-toplevel times)
                                         (and now (member :execute times))))
                           (loadp (member :load-toplevel times)))
                      (cond (loadp (dolist (part (cddr form)) (process part compilep)))
                            (compilep (dolist (part (cddr form)) (vm-top-level part compiler))))))
                   (otherwise
                    (multiple-value-bind (new changed) (expand-once form nil)
                      (if changed (process new now)
                          (let ((code (compile-form form compiler)))
                            (when (or now (member op '(defmacro define-compiler-macro define-setf-expander)))
                              (run-machine (start-machine code compiler)))
                            (push code chunks)))))))))
      (loop
        (multiple-value-bind (form next present) (read-in-session source cursor compiler)
          (unless present (return (nreverse chunks)))
          (setf cursor next)
          (process form nil))))))

(defun load-unit (chunks &optional (session (new-vm-session)))
  (let ((results nil))
    (dolist (code chunks (values-list results))
      (setf results (multiple-value-list (run-machine (start-machine code session)))))))

(export '(compile-unit load-unit))
