(in-package #:building-lisps)

;; Mutate the current registers only. The lists leading from K and WINDS
;; can also belong to a saved continuation, even after the program exits.
(defstruct (cek (:constructor start-cek (control &optional (env (control-env t)))))
  (mode :eval) control env k args winds (steps 0))

(defun dispatch-cek (m mode control k &optional env args)
  (setf (cek-mode m) mode (cek-control m) control (cek-k m) k
        (cek-env m) env (cek-args m) args)
  m)

(defun give (m value k)
  (dispatch-cek m :give value k))

(defun invoke-cek (m fn args k)
  (dispatch-cek m :apply fn k nil args))

(defun enter-body (m forms env k)
  (cond ((null forms) (give m nil k))
        ((null (cdr forms)) (dispatch-cek m :eval (car forms) k env))
        (t (dispatch-cek m :eval (car forms)
                         (cons (list :sequence (cdr forms) env) k) env))))

(defun enter-args (m fn forms rev env k)
  (if forms
      (dispatch-cek m :eval (car forms)
                    (cons (list :argument fn (cdr forms) rev env) k) env)
      (invoke-cek m fn (reverse rev) k)))

(defun cek-expression (m form env k)
  (cond
    ((literal-p form) (give m form k))
    ((symbolp form) (give m (lookup form env) k))
    (t
     (destructuring-bind (op &rest args) form
       (case op
         (quote (destructuring-bind (x) args (give m x k)))
         (if (destructuring-bind (test yes &optional no) args
               (dispatch-cek m :eval test (cons (list :branch yes no env) k) env)))
         (progn (enter-body m args env k))
         (let (destructuring-bind (specs &rest body) args
                (dispatch-cek m :eval (let-call specs body) k env)))
         (setq (destructuring-bind (name rhs) args
                 (dispatch-cek m :eval rhs (cons (list :assign (binding name env)) k) env)))
         (lambda (destructuring-bind (params &rest body) args
                   (give m (close-over params body env) k)))
         (otherwise (dispatch-cek m :eval op (cons (list :operator args env) k) env)))))))

(declaim (ftype function cross-winds wind-frame effect-application))

(defun continue-cek (m value stack)
  (if (null stack)
      (dispatch-cek m :done value nil)
      (let ((frame (car stack)) (k (cdr stack)))
        (case (car frame)
          (:branch
           (destructuring-bind (yes no env) (cdr frame)
             (dispatch-cek m :eval (if value yes no) k env)))
          (:sequence
           (destructuring-bind (forms env) (cdr frame)
             (enter-body m forms env k)))
          (:assign
           (setf (cdr (second frame)) value)
           (give m value k))
          (:operator
           (destructuring-bind (forms env) (cdr frame)
             (enter-args m value forms nil env k)))
          (:argument
           (destructuring-bind (fn forms rev env) (cdr frame)
             (enter-args m fn forms (cons value rev) env k)))
          ;; Part VIII. Only ordinary returns reach the prompt's finish procedure.
          (:prompt (let ((finish (fourth frame)))
                     (if finish (invoke-cek m finish (list value) k) (give m value k))))
          (:respond (invoke-cek m (second frame) (third frame) k))
          (otherwise (wind-frame m frame value k))))))

(defun jump-cek (m saved value)
  (let ((target (checked-k saved :cek)))
    (give m value (cross-winds (cek-winds m) (saved-k-winds saved) target))))

(defun cek-application (m fn args k)
  (cond
    ((eq fn :call/cc)
     (invoke-cek m (only-argument args) (list (save-k :cek k (cek-winds m))) k))
    ((saved-k-p fn) (jump-cek m fn (only-argument args)))
    ((eq fn :dynamic-wind)
     (destructuring-bind (before body after) args
       (invoke-cek m before nil (cons (list :enter (cons before after) body) k))))
    ((closure-p fn)
     (enter-body m (closure-body fn)
                 (extend (closure-params fn) args (closure-vars fn)) k))
    ((functionp fn) (give m (apply fn args) k))
    (t (effect-application m fn args k))))

(defun cek-step (m)
  (unless (eq (cek-mode m) :done)
    (incf (cek-steps m))
    (let ((x (cek-control m)) (k (cek-k m)))
      (ecase (cek-mode m)
        (:eval (cek-expression m x (cek-env m) k))
        (:give (continue-cek m x k))
        (:apply (cek-application m x (cek-args m) k)))))
  m)

(defun run-cek (m &optional observe)
  (loop
    (when observe (funcall observe m))
    (when (eq (cek-mode m) :done) (return (cek-control m)))
    (cek-step m)))

(defun cek (form &optional (env (control-env t)))
  (run-cek (start-cek form env)))

(defun resume-cek (saved value)
  (run-cek (jump-cek (start-cek nil) saved value)))

(export '(cek start-cek cek-mode cek-control cek-env cek-k cek-args cek-winds
          cek-steps cek-step run-cek resume-cek))
