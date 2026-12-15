(in-package #:building-lisps)

;; Source trees enter through CONST and through compile-time macro arguments.
;; Make placeholders first, then fill edges. Distinct source conses stay distinct.
(defun import-forest (m trees)
  (let* ((heap (heap-of m)) (cache (arena-literals heap))
         (seen (make-hash-table :test #'eq))
         (work (copy-list trees)) (missing nil) (pins nil))
    (loop while work for x = (pop work) do
      (when (and (consp x) (not (gethash x seen)))
        (setf (gethash x seen) t)
        (if (gethash x cache)
            (push (gethash x cache) pins)
            (progn (push x missing) (push (car x) work) (push (cdr x) work)))))
    (reserve m (length missing) pins)
    (dolist (x missing) (setf (gethash x cache) (new-pair heap nil nil)))
    (flet ((word (x)
             (typecase x
               (cons (gethash x cache))
               (integer (integer-word x))
               (t x))))
      (dolist (x missing)
        (let ((fields (object-at heap (word x))))
          (setf (svref fields 1) (word (car x)) (svref fields 2) (word (cdr x)))))
      (mapcar #'word trees))))

;; Never hand a raw guest address to a user at the host REPL. Its lifetime
;; could end at the very next call. A returned closure has a display name only.
(defstruct (closure-view (:constructor closure-view (name))) name)
(defmethod print-object ((value closure-view) out)
  (print-unreadable-object (value out)
    (format out "guest closure ~A" (closure-view-name value))))

(defun export-words (heap words)
  (let ((seen (make-hash-table)) (work nil))
    (flet ((value (word)
             (cond ((not (integerp word)) word)
                   ((not (pointer-p word)) (word-integer word))
                   ((gethash word seen))
                   ((eql +pair+ (tag-of word))
                    (push word work)
                    (setf (gethash word seen) (cons nil nil)))
                   (t
                    (let ((code (svref (object-at heap word +closure+) 1)))
                      (setf (gethash word seen) (closure-view (chunk-name code))))))))
      (let ((answers (mapcar #'value words)))
        (loop while work for word = (pop work) do
          (let ((cell (gethash word seen)) (fields (object-at heap word +pair+)))
            (setf (car cell) (value (svref fields 1))
                  (cdr cell) (value (svref fields 2)))))
        answers))))

(defun pair-word-p (word) (eql (tag-of word) +pair+))

(defun pair-part (heap word index)
  (when word
    (unless (pair-word-p word) (error "Expected a cons or NIL"))
    (svref (object-at heap word +pair+) index)))

(defun list-words (heap word)
  "Walk only the spine. The elements are still guest words."
  (loop while word
        collect (pair-part heap word 1)
        do (setf word (pair-part heap word 2))))

(defun build-spine (m items &optional tail)
  ;; The last argument of APPEND is shared. It too can move during RESERVE.
  (let ((roots (cons tail items)))
    (reserve m (length items) roots)
    (let ((result (first roots)))
      (dolist (x (reverse (rest roots)) result)
        (setf result (new-pair (heap-of m) x result))))))

(defun numeric-primitive (fn)
  (lambda (&rest words)
    (let ((result (apply fn (mapcar #'word-integer words))))
      (if (integerp result) (integer-word result) result))))

(defun word-primitives (heap)
  (append
   (list (cons 'cons :cons) (cons 'list :list) (cons 'append :append)
         (cons 'rplaca (lambda (x value)
                         (setf (svref (object-at heap x +pair+) 1) value) x))
         (cons 'rplacd (lambda (x value)
                         (setf (svref (object-at heap x +pair+) 2) value) x))
         (cons (intern "FOREIGN-ABS" :building-lisps.names)
               (lambda (word) (integer-word (foreign-abs (word-integer word)))))
         (cons 'car (lambda (x) (pair-part heap x 1)))
         (cons 'cdr (lambda (x) (pair-part heap x 2)))
         (cons 'eq #'eql) (cons 'eql #'eql) (cons 'null #'null)
         (cons 'atom (lambda (x) (not (pair-word-p x))))
         (cons 'integerp (lambda (x) (eql 0 (tag-of x))))
         (cons 'values #'values)
         (cons 'gensym (lambda (&optional (n nil supplied))
                         (if supplied (gensym (word-integer n)) (gensym))))
         (cons 'funcall :funcall) (cons 'apply :apply) (cons 'macroexpand-1 :expand))
   (loop for (name . fn) in (primitives)
         when (member name '(+ - * = <)) collect (cons name (numeric-primitive fn)))))
