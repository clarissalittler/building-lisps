# 66. Five values for one place

Take a pair of integers. I'd like to increase the left
one if a test succeeds and the right one if it fails.
This seems a reasonable thing to write.

```lisp
(incf (side (next-pair) (which-side)) 2)
```

Here's a tempting way to expand it.

```lisp
(setf (side (next-pair) (which-side))
      (+ (side (next-pair) (which-side)) 2))
```

What if `next-pair` actually does what its name suggests?
I could easily end up reading a number from somebody else's
pair. Even a correct implementation of `setf` couldn't save
this expansion. The *macro that wrote it* has already
duplicated two calls.

Back in Chapter 3 we faced a much smaller version of this
problem. Evaluating `n` gave us an integer. To change `n`
we had to stop one step earlier and keep the binding pair.
We could then read its cdr, do some arithmetic, and write
back through the very same pair.

What would we need to keep for `side`? A reference to the
pair would be a good start, but it wouldn't tell us which
half to change. We'd also like the answer to `which-side`.
Once we have both answers we can read or write as often as
we please without calling either of the original functions
again. The question is how a macro that has never heard
of `side` can find out what needs saving.

## Put a price on evaluation

```lisp
(defun side (pair pick-left)
  (if pick-left (car pair) (cdr pair)))

(define-setf-expander side (pair pick-left)
  (let ((p (gensym)) (left (gensym)) (new (gensym)))
    (values (list p left)
            (list pair pick-left)
            (list new)
            `(progn (if ,left (rplaca ,p ,new) (rplacd ,p ,new)) ,new)
            `(side ,p ,left))))

(let ((cell (cons 40 7)) (log nil))
  (flet ((note (tag value)
           (setq log (cons tag log))
           value))
    (list (incf (side (note 'pair cell) (note 'which t))
                (note 'delta 2))
          cell log)))
; macros => (42 (42 . 7) (DELTA WHICH PAIR))
```

Run [place.lisp](../examples/place.lisp) under `cl`, `vm`
and `file`. Read the log backwards. We selected the pair,
decided which side, and evaluated the increment. Nothing
ran twice. Change `t` to `nil` at the call site. I get 9
and `(40 . 9)` with exactly the same log.

## Design the contract from the consumer's end

A macro like `incf` needs to know how to find the location
once, read it, compute a new value and store it. The
[setf expander](https://www.lispworks.com/documentation/HyperSpec/Body/m_defi_3.htm)
returns five values. Here's what they mean for our call,
using short names for the uninterned symbols.

| Value | Example | Consumer's job |
| --- | --- | --- |
| Temporary names | `(P LEFT)` | Bind these in order |
| Value forms | `((note 'pair cell) (note 'which t))` | Evaluate one for each temporary |
| Store variables | `(NEW)` | Bind to the replacement values |
| Writing form | `(progn (if LEFT (rplaca P NEW) (rplacd P NEW)) NEW)` | Execute with all three names in scope |
| Reading form | `(side P LEFT)` | Use only if we need the old value |

Assemble the pieces by hand before opening
[store-form](../src/places.lisp). For `incf` I get the
following shape.

```lisp
(let* ((p (note 'pair cell))
       (left (note 'which t)))
  (multiple-value-bind (new) (+ (side p left) (note 'delta 2))
    (progn (if left (rplaca p new) (rplacd p new)) new)))
```

The store form returns `new`. Both destructive pair operations
return the pair. What would the first element of our answer
have been if we'd simply returned the result of the `if`?

The `setf` consumer uses the new value expression directly.
It doesn't need the reading form. Try assigning to a place
whose current value would be an error to read.

## Let another expander do it

Suppose I call the first element of a pair its head.
I already have a perfectly good way to set its `car`. I'd
hate to have to repeat all the decisions about evaluation
order just to give the same place a second spelling. Can we
translate the request while the caller's environment is
still available?

```lisp
(define-setf-expander head-place (x &environment env)
  (get-setf-expansion (list 'car x) env))
(let ((cell (list 40)))
  (symbol-macrolet ((amount (head-place cell)))
    (setq amount 41)
    (incf amount)
    cell))
; macros => (42)
```

Our [get-setf-expansion](https://www.lispworks.com/documentation/HyperSpec/Body/f_get_se.htm)
first expands the outside of the place in the caller's
environment. `setq` on a symbol macro goes through `setf`.
For `amount` the expander ultimately needs the recipe for
`(car cell)`. All five values have to survive the return
from `head-place` in both evaluators.

## Lab · Go back to the gauge

The object system lives in the direct interpreter. Use `cl`
for this one.

```lisp
(defclass gauge () ((n :initform 41 :accessor reading)))
(defparameter *g* (make-instance 'gauge))
(defmacro current-reading () '(reading *g*))
(incf (current-reading))
; clos => 42
```

Find the point where the macro's expansion becomes a place
the Chapter 55 writer understands. Now use a local macro
to change which gauge we're reading. What information would
be lost if we always passed `nil` as the environment?

As a final exercise, write a `swap` macro for two single-store
places. Each place can have side effects. Save both locations
and both old values before doing either write. What should
happen when the two locations turn out to be the same?

Compare your version with [the worked swap](../examples/swap.lisp).
It uses the *other* place's store variable to save each
old value. Run it under `cl` and `vm`. How many times
should `fetch` be called for two locations in one pair?

[Next · When does the macro exist?](67-phases.md)
