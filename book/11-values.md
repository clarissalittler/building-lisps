# 11. How many answers did we get?

Suppose our simplifier wants to tell us both what it simplified
and how many units it spent. We could return `(list tree cost)`.
That would work, but it would change every existing caller. One
that used to ask for the operator with `(car (simplify tree))`
would suddenly get back a whole tree.

What if we put the simplified tree first and made it possible for
the caller to ask for any further answers? An old caller could
keep using `car`. A caller interested in the cost could arrange
to receive both values. The body of `simplify` could be identical
in the two cases. The difference would be in the expression
surrounding the call.

In Common Lisp, `values` delivers as many answers as you give
it arguments. To see all of them at once we'll use
`multiple-value-list`, which collects the answers into a list.
Count how many answers cross the gap between the two operators
in each of these four calls.

```lisp
(list (multiple-value-list (values))
      (multiple-value-list (values nil))
      (multiple-value-list (values '(a b)))
      (multiple-value-list (values 'a 'b)))
; cl => (NIL (NIL) ((A B)) (A B))
```

There are four cases here. If we had decided to return a plain list
whenever we had more than one answer, we would have spent the weekend
trying to distinguish the last two.

Run `sbcl --script run.lisp cl "(values 3 4)"`. The driver prints two
lines. Now try `(values)`. The line beginning with a semicolon is a
diagnostic from the driver. The guest supplied no objects to print.

## Let the consumer decide

In a one-value context, use the first result or `nil` if there wasn't
one. In a context that forwards results, preserve all of them. In a
context that ignores results, make sure side effects still happen.

```lisp
(defun pair-up () (values 20 22))
(list (pair-up)
      (multiple-value-list (if t (pair-up) nil))
      (multiple-value-list (let ((x (pair-up))) x))
      (values))
; cl => (20 (20 22) (20) NIL)
```

Mark the four calls, including the last call of `values`, with their
consumers. The first supplies an ordinary argument. The second
supplies the result of `if`, which goes directly to `multiple-value-list`.
The third initializes a variable. The fourth supplies an ordinary
argument despite having returned nothing.

Our implementation uses the host's own [multiple values](https://www.lispworks.com/documentation/HyperSpec/Body/f_values.htm)
as the calling convention for `interpret`. This saves some work and
provides an impressive number of ways to make a one-line mistake.

## Find the lossy line

Consider this perfectly sensible definition from Chapter 3.

```lisp
(defun sequence-value (forms evaluate)
  (let ((result nil))
    (dolist (form forms result)
      (setf result (funcall evaluate form)))))
```

Stop after the assignment. Where is the second result? We had only
one variable to assign to. No amount of cleverness in `values` will
get it back.

Write a replacement for bodies. Evaluate all but the final form for
effect. Return directly from the evaluator on the last one. Handle an
empty body separately.

```lisp
(defun eval-body (forms scope)
  (loop while (cdr forms) do (interpret (pop forms) scope))
  (if forms (interpret (car forms) scope) nil))
```

That's the definition in [interpreter.lisp](../src/interpreter.lisp).
Follow the return path from `values` through `invoke`, `interpret`,
`eval-body` and `call-procedure`. Make a list of all the local variables
you would be tempted to add for debugging. Every time you introduce
one to hold the result, you may be changing the program.

```lisp
(defun none () 10 (values))
(list (multiple-value-list (none))
      (multiple-value-list (progn))
      (multiple-value-list (funcall #'values 1 2 3)))
; cl => (NIL (NIL) (1 2 3))
```

## Give the caller some names

Implement `multiple-value-bind`. Evaluate the producing form exactly
once, before binding anything. Collect its results with the host
`multiple-value-list`. For each requested name, pop one element and
bind it. When you run out of elements, `pop` on the empty list
conveniently yields `nil`. Discard any extra elements.

```lisp
(let ((n 0))
  (multiple-value-bind (a b c) (values (setq n (+ n 1)) n)
    (list a b c n)))
; cl => (1 1 NIL 1)
```

```lisp
(multiple-value-list
  (multiple-value-bind (a b) (values 20 22 99)
    (values (+ a b) (- b a))))
; cl => (42 2)
```

The binding form's own result is whatever the body returns. Check the
[standard description](https://www.lispworks.com/documentation/HyperSpec/Body/m_multip.htm).
The same technique gives us the file runner from Chapter 6. When it
must retain results across a read, it collects them, then uses the
host `values-list` to return them after seeing end of input.

## Lab · A macro that loses an answer

There isn't a single mention of multiple values in the
library we wrote in Chapter 9. That's a reason to go back
and test it. In particular, `or` sometimes saves an answer
in a temporary variable. How many answers fit in there?

```lisp
(list (multiple-value-list (or (values 1 2) 3))
      (multiple-value-list (or nil (values 1 2)))
      (multiple-value-list (and t (values 1 2)))
      (multiple-value-list (cond ((values 1 2)))))
; cl => ((1) (1 2) (1 2) (1))
```

Expand each by hand using [base.lisp](../lib/base.lisp). Underline
the first place the producer's result goes into a single variable.
The first and fourth expansions have such a place. The second and
third end with the original form in a result position.

One might shorten the expansion of a final bodyless `cond` clause to
the test-form alone. Try the edit in your copy of the library.
The last result becomes `(1 2)`. It took us two chapters to produce
a counterexample to an optimization that saved one branch.

[Next · Getting out](12-control.md)
