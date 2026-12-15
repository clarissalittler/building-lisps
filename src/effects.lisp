(in-package #:building-lisps)

;; A segment includes the matching delimiter but none of its caller's frames.
;; HOOKS holds only the winders between the operation and the delimiter.
(defstruct (segment (:constructor segment (frames hooks))) frames hooks)

(defmethod print-object ((value segment) stream)
  (print-unreadable-object (value stream)
    (format stream "segment ~D frames" (length (segment-frames value)))))

(defun effect-env ()
  (pairlis (mapcar #'read-one '("reset" "shift" "handle" "perform" "append" "reverse"))
           (list :reset :shift :handle :perform #'append #'reverse)
           (control-env t)))

(defun operation-name (name)
  (unless (and name (symbolp name)) (error "Expected a non-NIL operation name"))
  name)

(defun cut-segment (stack winds name)
  ;; NIL names a RESET. Count the active extents that the cut crosses.
  (let ((frames nil) (hooks nil))
    (loop for tail on stack for frame = (car tail) do
      (push frame frames)
      (case (car frame)
        (:depart (push (pop winds) hooks))
        (:prompt
         (when (eq name (second frame))
           (return-from cut-segment
             (values (segment (nreverse frames) (nreverse hooks)) tail winds)))))))
  (if name (error "Unhandled operation ~S" name) (error "SHIFT needs a RESET")))

(defun capture-effect (m k name payload)
  (multiple-value-bind (part boundary outer) (cut-segment k (cek-winds m) name)
    ;; A SHIFT receiver runs inside the reset. A handler clause runs
    ;; outside its own handler. Both start after any outgoing AFTER hooks.
    (let* ((fn (if name (third (car boundary)) payload))
           (args (if name (list payload part) (list part)))
           (rest (if name (cdr boundary) boundary))
           (target (cons (list :respond fn args) rest)))
      (give m nil (cross-winds (cek-winds m) outer target)))))

(defun compose-segment (m part value k)
  ;; Copy the saved list spines. Share the lexical cells and the current tail.
  (let ((path (append (segment-hooks part) (cek-winds m)))
        (target (append (segment-frames part) k)))
    (give m value (cross-winds (cek-winds m) path target))))

(defun effect-application (m fn args k)
  (case fn
    (:reset
     (invoke-cek m (only-argument args) nil (cons (list :prompt nil nil nil) k)))
    (:shift (capture-effect m k nil (only-argument args)))
    (:handle
     (destructuring-bind (name body clause &optional finish) args
       (invoke-cek m body nil (cons (list :prompt (operation-name name) clause finish) k))))
    (:perform
     (destructuring-bind (name value) args
       (capture-effect m k (operation-name name) value)))
    (otherwise
     (if (segment-p fn)
         (compose-segment m fn (only-argument args) k)
         (error "Cannot call ~S" fn)))))

(defun effects (form)
  (cek form (effect-env)))

(export '(effects effect-env))
