(in-package #:building-lisps)

(defstruct (offer (:constructor offer (name function &optional key))) name function key)
(defmethod print-object ((item offer) out)
  (print-unreadable-object (item out) (format out "restart ~A" (offer-name item))))

(defun guest-find-restart (id)
  (if (offer-p id)
      (find id *guest-restarts*)
      (find id *guest-restarts* :key #'offer-name)))

(defun guest-invoke-restart (id &rest arguments)
  (let* ((item (or (guest-find-restart id) (error "No active restart ~S" id)))
         (fn (offer-function item)))
    (if (offer-key item)
        (throw (offer-key item) (lambda () (apply #'invoke fn arguments)))
        (apply #'invoke fn arguments))))

(defun new-offer (name fn &optional key)
  (unless (and name (symbolp name)) (error "Expected a named restart"))
  (offer name fn key))

(defun eval-restart-bind (args scope)
  (destructuring-bind (bindings &rest body) args
    (let* ((group (loop for spec in bindings collect
                    (destructuring-bind (name expression) spec
                      (new-offer name (interpret expression scope)))))
           (*guest-restarts* (append group *guest-restarts*)))
      (eval-body body scope))))

(defun eval-restart-case (args scope)
  (destructuring-bind (expression &rest clauses) args
    (call-case
     (lambda (key)
       (let* ((group (loop for (name parameters . forms) in clauses collect
                       (new-offer name (make-guest-function nil parameters forms scope) key)))
              (*guest-restarts* (append group *guest-restarts*)))
         (interpret expression scope))))))

(defun condition-functions ()
  (list (cons 'make-condition #'make-notice)
        (cons 'signal #'guest-signal)
        (cons 'error #'guest-error)
        (cons 'find-restart #'guest-find-restart)
        (cons 'restart-name #'offer-name)
        (cons 'compute-restarts (lambda () (copy-list *guest-restarts*)))
        (cons 'invoke-restart #'guest-invoke-restart)))
