(in-package #:building-lisps)

;; ENV is a list of vectors, innermost first. A closure saves this list.
(defstruct compiled-procedure code env)
(defmethod print-object ((fn compiled-procedure) out)
  (print-unreadable-object (fn out)
    (format out "closure ~A" (chunk-name (compiled-procedure-code fn)))))

(defstruct registers code (pc 0) env args stack dynamic)
(defstruct (mark (:constructor mark (kind saved &optional key pending)))
  kind saved key pending)
(defstruct transfer destination results failure)
(defstruct machine session registers controls results done failure)

(defun activation (code env args dynamic)
  (make-registers :code code :env (cons (make-array (chunk-slots code) :initial-element :empty) env)
                  :args args :dynamic dynamic))

(defun start-machine (code session &optional env args)
  (make-machine :session session :registers (activation code env args nil)))

(defun slot-vector (r address)
  (nth (car address) (registers-env r)))

(defun fetch-slot (r address)
  (aref (slot-vector r address) (cdr address)))

(defun machine-cell (m name)
  (or (assoc name (registers-dynamic (machine-registers m)))
      (assoc name (session-specials (machine-session m)))
      (error "Unbound variable ~S" name)))

(defun enter-procedure (m fn args kind)
  (let ((caller (machine-registers m)))
    (push (mark kind caller) (machine-controls m))
    (setf (machine-registers m)
          (activation (compiled-procedure-code fn) (compiled-procedure-env fn)
                      args (registers-dynamic caller)))))

(defun vm-call (m fn args)
  ;; FUNCALL and APPLY rearrange the pending call. Only the final callee
  ;; needs a return address. Never recurse into the host for a guest call.
  (let ((session (machine-session m)))
    (loop
      (cond
        ((eq fn :funcall)
         (unless args (error "FUNCALL needs a function"))
         (setf fn (pop args)))
        ((eq fn :apply)
         (setf fn (pop args))
         (unless (and args (listp (car (last args)))) (error "APPLY needs a final list"))
         (setf args (append (butlast args) (car (last args)))))
        ((eq fn :expand)
         (destructuring-bind (form &optional environment) args
           (let ((pair (and (consp form) (assoc (car form) (session-macros session)))))
             (if (and pair (not environment) (not (transformer-p (cdr pair))))
                 (enter-procedure m (cdr pair) (cdr form) :expanded)
                 (setf (machine-results m) (multiple-value-list (expand-once form environment))))))
         (return))
        ((symbolp fn) (setf fn (lookup fn (session-functions session))))
        ((compiled-procedure-p fn)
         (enter-procedure m fn args :return)
         (return))
        ((functionp fn)
         (setf (machine-results m) (multiple-value-list (apply fn args)))
         (return))
        (t (error "Not a callable guest object: ~S" fn))))))

(defun vm-return (m)
  (let ((record (pop (machine-controls m))))
    (cond ((null record) (setf (machine-done m) t))
          (t (ecase (mark-kind record)
               (:return)
               (:expanded (setf (machine-results m) (list (first (machine-results m)) t))))
             (setf (machine-registers m) (mark-saved record))))))

(defun save-point (m kind pc &optional key)
  ;; Copy the registers. Share the existing list tails and mutable cells.
  (let ((saved (copy-registers (machine-registers m))))
    (setf (registers-pc saved) pc)
    (push (mark kind saved key) (machine-controls m))))

(defun begin-cleanup (m record pending)
  (setf (machine-registers m) (mark-saved record))
  (push (mark :resume nil nil pending) (machine-controls m)))

(defun carry (m pending)
  ;; A cleanup can itself start a transfer. Crossing its :RESUME mark
  ;; discards the superseded transfer, including any saved results.
  (loop for record = (pop (machine-controls m)) do
    (cond ((null record)
           (setf (machine-done m) t (machine-failure m) (transfer-failure pending))
           (return))
          ((eq record (transfer-destination pending))
           (setf (machine-registers m) (mark-saved record)
                 (machine-results m) (transfer-results pending))
           (return))
          ((eq (mark-kind record) :protect)
           (return (begin-cleanup m record pending))))))

(defun transfer-to (m kind key &optional (same #'eq))
  (let ((dest (find-if (lambda (rec)
                         (and (eq kind (mark-kind rec)) (funcall same key (mark-key rec))))
                       (machine-controls m))))
    (unless dest
      (if (eq kind :catch) (error "Unbound catch tag ~S" key) (error 'control-error)))
    (carry m (make-transfer :destination dest :results (machine-results m)))))

(defun machine-instruction (m op arg)
  (let* ((r (machine-registers m))
         (session (machine-session m))
         (primary (first (machine-results m))))
    (flet ((one (x) (setf (machine-results m) (list x))))
      (ecase op
        (:const (one arg))
        (:push (push primary (registers-stack r)))
        (:pop (one (pop (registers-stack r))))
        (:global (one (lookup arg (session-functions session))))
        (:call
         (let ((args nil))
           (dotimes (i arg) (push (pop (registers-stack r)) args))
           (vm-call m (pop (registers-stack r)) args)))
        (:return (vm-return m))
        (:jump (setf (registers-pc r) arg))
        (:if-nil (unless primary (setf (registers-pc r) arg)))
        (:load (one (fetch-slot r arg)))
        (:store (setf (aref (slot-vector r arg) (cdr arg)) primary)
                (one primary))
        (:close (one (make-compiled-procedure :code arg :env (registers-env r))))
        (:transform
         (destructuring-bind (kind name whole environment) arg
           (one (install-transformer kind name (transformer primary whole environment)))))
        ((:define :macro)
         (setf (session-functions session) (remove arg (session-functions session) :key #'car)
               (session-macros session) (remove arg (session-macros session) :key #'car))
         (if (eq op :macro)
             (push (cons arg primary) (session-macros session))
             (push (cons arg primary) (session-functions session)))
         (one arg))
        (:argument
         (unless (registers-args r) (error "Missing argument"))
         (one (pop (registers-args r))))
        (:present (one (consp (registers-args r))))
        (:rest (one (registers-args r)) (setf (registers-args r) nil))
        (:end-args (when (registers-args r) (error "Too many arguments")))
        (:special
         (let ((value (cdr (machine-cell m arg))))
           (when (eq value *unbound-marker*) (error "Unbound variable ~S" arg))
           (one value)))
        (:set-special (setf (cdr (machine-cell m arg)) primary) (one primary))
        (:proclaim
         (unless (assoc arg (session-specials session))
           (push (cons arg *unbound-marker*) (session-specials session)))
         (one (eq (cdr (machine-cell m arg)) *unbound-marker*)))
        (:bind (push (cons arg primary) (registers-dynamic r)))
        (:unbind (setf (registers-dynamic r) (nthcdr arg (registers-dynamic r))))
        (:collect (one (machine-results m)))
        (:unpack
         (let ((remaining (machine-results m)))
           (dotimes (i arg) (push (pop remaining) (registers-stack r)))))
        (:token (one (gensym)))
        ((:block :catch) (save-point m op arg primary))
        (:leave (pop (machine-controls m)))
        (:escape (transfer-to m :block (fetch-slot r arg)))
        (:throw (transfer-to m :catch (pop (registers-stack r))))
        (:protect (save-point m op arg))
        (:finish (begin-cleanup m (pop (machine-controls m)) (machine-results m)))
        (:resume
         (let ((pending (mark-pending (pop (machine-controls m)))))
           (if (transfer-p pending)
               (carry m pending)
               (setf (machine-results m) pending))))))))

(defun describe-step (m &optional (out *standard-output*))
  (let* ((r (machine-registers m)) (code (registers-code r))
         (*package* (find-package :building-lisps.names))
         (*print-pretty* nil) (*print-level* 4) (*print-length* 8))
    (format out "~&~A " (chunk-name code))
    (instruction-line code (registers-pc r) out)
    (format out "  values=~S stack=~S control=~S~%"
            (machine-results m) (registers-stack r)
            (loop for rec in (machine-controls m) repeat 8 collect (mark-kind rec)))))

(defun vm-step (m &optional (execute #'machine-instruction))
  (unless (machine-done m)
    (let ((r (machine-registers m)))
      (multiple-value-bind (op arg) (decode (registers-code r) (registers-pc r))
        (incf (registers-pc r) 3)
        (handler-case (funcall execute m op arg)
          (error (e) (carry m (make-transfer :failure e)))))))
  (when (machine-failure m) (error (machine-failure m)))
  (machine-results m))

(defun run-machine (m &optional trace-output)
  (let ((*session* (machine-session m)))
    (loop until (machine-done m) do
      (when trace-output (describe-step m trace-output))
      (vm-step m)))
  (when (machine-failure m) (error (machine-failure m)))
  (values-list (machine-results m)))
