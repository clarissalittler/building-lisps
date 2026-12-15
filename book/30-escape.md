# 30. Does anybody need a function object?

Last chapter we made a closure small enough to carry away
without taking the entire frame with it. Now imagine that I
promise to do all my counting here, before I leave. Would
you still go to the trouble of making me something to carry?

Compare these two calls with the counter we returned to its
caller. Look for a place where anybody gets hold of `bump`
long enough to save it.

```lisp
(let ((n 40))
  (flet ((bump (x) (setq n (+ n x))))
    (list (bump 1) (bump 1) n)))
; opt => (41 42 42)
```

We know the code for `bump`. We know where to find the box for
`n`. Every call to `bump` takes place in the activation that
created it. We seem to be going to a certain amount of trouble to
put those two things together, store the result and then immediately
take it apart again.

```sh
sbcl --script run.lisp dis < examples/direct.lisp
sbcl --script run.lisp plan < examples/direct.lisp
sbcl --script tools/compare.lisp examples/direct.lisp
```

Compare the `FLAT` and `DIRECT` rows. One `CLOSE` has disappeared.
Two `DIRECT` instructions have appeared. We allocated seven objects
instead of eight. Account for all seven before going on.

There's a top-level frame, one box for `n`, two activations of
`bump` and three pairs in the result. We haven't taken the function
body and pasted it into the caller. We still call it twice.

There's an important difference between calling `bump` twice
and making `bump` twice. In the program above the `flet` runs
once. The two calls each need a place to put a new value of
`x`, but they can both get at the same box for `n`. We've
saved the one allocation that used to happen at the `flet`.
The two activations still have to take place.

To decide whether we can do this, read the body of the `flet`
as if you were looking for a way to embarrass the compiler.
Where could somebody have got hold of the procedure and
kept it for later? A place where that can happen is what
we mean here by an *escape*.

## What would make that unsafe?

```lisp
(defun get-bump (n)
  (flet ((bump (x) (setq n (+ n x))))
    #'bump))
(let ((f (get-bump 40)))
  (list (funcall f 1) (funcall f 1)))
; opt => (41 42)
```

The caller of `get-bump` receives an object it can invoke long
after the creating activation has returned. The function *escapes*.
We'd better give it an environment that can survive that long.

Escape analysis asks whether a value might get outside a specified
region. Our region is one activation. We can establish a useful
sufficient condition from the bytecode and a few notes the compiler
made while emitting it.

1. Identify a local function by its slot. Record the address of
   the `CLOSE` that initializes it. The following instruction is
   its `STORE`.
2. Reject a slot if a child needs it. We already have that
   information in `chunk-boxed`.
3. For each load of that slot in this chunk, check whether it was
   emitted as the operator of a call. Reject the slot on the first
   other use.

In step three, why can't we just look for a `PUSH` after the load?
Compare the listings for `(flet ((f () 1)) (f))` and
`(flet ((f () 1)) (list #'f))`. The argument and the operator
both go on the operand stack. That's why [compile-call](../src/compiler.lisp)
records the byte offset at which it begins compiling an operator.

## Rewrite the successful cases

At offsets 12 and 15 in the [first program](../examples/direct.lisp)
replace the definition's `CLOSE` and `STORE` with `NOP`. We don't
need the instructions but we do like our branch destinations.
At offsets 24 and 42, replace the two loads of the function with
`DIRECT` and the chunk for `bump`.

The code object is a private marker on the operand stack. It can
stay there while we evaluate arbitrary arguments. At call time
`enter-flat` recognizes the marker and gathers the boxes directly
from the caller. Try to predict this result.

```lisp
(let ((x 10))
  (flet ((plus-x (y) (+ x y)))
    (plus-x (progn (setq x 40) 2))))
; opt => 42
```

We can also recognize an immediately applied lambda. Its `CLOSE`
occupies an operator position all by itself. There isn't even a
slot to check.

```lisp
(let ((x 40))
  ((lambda (y) (+ x y)) 2))
; opt => 42
```

## Lab · Make it decline an optimization

Write `direct-sites`. Return an association list mapping instruction
addresses to either `:nop` or the child chunk to use for `DIRECT`.
Look up the compiler's notes in `chunk-definitions` and
`chunk-operators`. Do this *before* rewriting any of the loads.
What if you convert the first use, remove the definition and then
discover that the last use takes the function's value?

```lisp
(flet ((answer () 21))
  (+ (answer) (funcall #'answer)))
; opt => 42
```

Our analysis declines this case. We can see that the second use
also invokes `answer` immediately. The compiler treats it as an
argument to another function. Extending the proof to this one
particular example is an interesting exercise. What would happen
if that other function could be redefined?

Look at the decision tests in [conversion-tests.lisp](../tests/conversion-tests.lisp).
An optimizer that always says “possibly escapes” can get full marks
on the answers above. We also check which instructions it emitted.

[Next · Who is waiting for the answer?](31-tail.md)
