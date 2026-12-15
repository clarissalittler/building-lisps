# 17. What a call costs

I'd like to call a function with 40 and have its second argument
default to two more than the first. Call the parameters `x` and
`y`. The default for `y` will be `(+ x 2)`.

Who should supply the 42? It might seem natural to make the
caller add the missing argument. But consider a call made with
`funcall`. The compiler could be looking at a variable whose
value will be one of a dozen functions. Each function could have
an entirely different notion of what a nice default would be.

Even if we knew which function we were calling, the `x` in the
default belongs to the new invocation. We want the same lexical
bindings when evaluating `(+ x 2)` as we'll have at the start of
the body, apart from those we haven't made yet. So we'll put a
short program at the entrance to the function. Every caller,
however it found us, will end up running it. This little program
is called the *prologue*.

Let's step through one. Watch for the moment when the machine
can tell the difference between leaving out an argument and
giving it a value of `nil`.

```lisp
; step
((lambda (x &optional (y (+ x 2) supplied))
   (list y supplied))
 40)
; vm => (42 NIL)
```

Stop at `PRESENT`. The argument list is empty. The machine has already
consumed 40 and stored it in the first slot. Step past `IF-NIL`.
The next few instructions are ordinary code for addition. The compiler
has given the default expression an address inside the procedure.

Try supplying an explicit `nil` for `y`. Run the modified expression
with `run.lisp trace`. The argument list just before `PRESENT` is now
`(NIL)`. The default code is still in the chunk. We jump right over it.

## Compile the calling convention

Chapter 7's parameter parser is still useful. Feed its description to
`compile-parameters` and write the following prologue.

| Parameter | Code to emit |
| --- | --- |
| Required | `ARGUMENT`, then install the binding |
| Optional | `PRESENT`, branch to default if false, otherwise take an argument, then join and bind |
| Supplied-p flag | Save the presence test with `PUSH` before the branch, recover it with `POP` after binding the value |
| Rest | `REST`, which takes the entire remaining argument list |
| End | `END-ARGS`, which complains if anything is left |

Where do you put the compilation of the default relative to the
installation of its own variable? Try the following.

```lisp
(let ((y 40))
  ((lambda (&optional (y (+ y 2))) y)))
; vm => 42
```

The initializer sees the outer `y`. The body sees the new one.
Compile the default in the layout that includes all earlier parameters
and then extend that layout.

## Calling without growing the stack twice

At run time `funcall` peels the first value off the argument list
and starts dispatch again. `apply` does the same, but also spreads
the last list. The loop in `vm-call` eventually finds a compiled
procedure or a primitive. How many guest return addresses do we need
to push for the following call, excluding the top level?

```lisp
(funcall #'apply (lambda (a b) (- a b)) 50 '(8))
; vm => 42
```

One. Neither `funcall` nor `apply` has anything left to do after
dispatching. The lambda needs a return address, and subtraction
runs as a primitive. Change `#'apply` to `'apply` and follow the
extra global lookup. There's still only one return address.

## Several answers in one register

We can now be more precise about Chapter 14's convention. When the
machine returns three values its result register contains a list of
length three. When it returns one list of length three, the register
contains a one-element list. There is no instruction that needs to
guess which case occurred.

```lisp
(multiple-value-bind (x y z) (values 20 22)
  (list (+ x y) z (multiple-value-list (values))
        (multiple-value-list (values nil))))
; vm => (42 NIL NIL (NIL))
```

`COLLECT` wraps the register in another list. `UNPACK 3` takes three
values, padding with `nil`, and pushes them in order. Now the same
code that installs parallel `let` bindings can pop them in reverse
order. By contrast, `PUSH` always takes just the primary value.
Check this last rule with `(list (values 1 2) (values 3 4))`.

## Bindings that follow a call

In Chapter 10 we could give a computation a temporary budget.
What if it hands us two answers? On the way out we have to
undo the temporary binding without disturbing either answer.
Let's watch that happen with one special variable, `x`.

```lisp
; step
(let ((x 2))
  (declare (special x))
  (values x 3))
; vm => 2
```

The marked expectation checks the primary value. At the last step
the result register should say `(2 3)`. Watch the dynamic cells at
`BIND` and `UNBIND`. Neither operation requires a lexical slot for
`x`. The current chunk has zero slots.

A lexical address is settled by the compiler. A special reference
carries a name to look up in the current dynamic list, falling back
to the session. A new activation inherits the caller's list. When it
returns, restoring the caller's registers restores the old head.
An assignment to a shared cell still persists.

```lisp
(defparameter *base* 10)
(defun read-base-now () *base*)
(list (let ((*base* 42)) (read-base-now)) (read-base-now))
; vm => (42 10)
```

## Lab · Thirty thousand unfinished additions

If a guest call still secretly made a recursive call to the
host evaluator, how far down could we get before the host
stack gave us away? We'll leave a little arithmetic pending
at every level so there's no question of simply forgetting
the callers. Try the command with 3 before you try 30000.

```sh
sbcl --script run.lisp vm '(labels ((down (n)
  (if (= n 0) 0 (+ 1 (down (- n 1)))))) (down 30000))'
```

Use `trace` in place of `vm` for the short run. At the base case each
suspended caller is waiting to add 1. This is deliberately a non-tail
call. A host loop can perform all the guest calls because their saved
registers live in ordinary data structures.

The result is 30000. Space still grows with the number of calls.
In addition to a return address, count the implicit named blocks,
argument lists and pending operands. If we move the addition into an
accumulator, which records could a tail-call optimization safely
reuse? Put a cleanup around the recursive call before deciding.

[Next · A compiler that needs a running Lisp](18-expansion.md)
