# 70. Can a function replace itself?

Reloading the rates file changed what the next customer
would pay. I'm more concerned about the customer whose bill
we're halfway through computing.

There are three ways the old definition might matter. A call
might already be running it. A caller might have saved the
function object. Or somebody might use the name again. Let's
arrange for all three to happen in one expression. Watch
especially for the addition of 1. Which version of `amount`
put it there, and which will supply the other operand?

```lisp
(defun amount (n)
  (if (= n 0)
      2
      (progn
        (defun amount (k) (* k 6))
        (+ 1 (amount n)))))
(let ((old #'amount))
  (list (amount 7) (amount 7) (funcall old 0)))
; live => (43 42 2)
```

This experiment is specific to the guest. I want to see a definition
change during a call without introducing threads, a timer or any
uncertainty about when the change occurred.

Pause just after the inner `defun`. Write down three things.

| Place | Contents |
| --- | --- |
| Lexical binding of `old` | The original procedure |
| Global function binding of `amount` | The multiplication procedure |
| Pending work of the first call | Add one after calling `amount` on 7 |

The pending addition belongs to an invocation of the first
procedure. That procedure still has its body and the binding
of `n`. Looking up the operator in the pending call finds the
replacement. We multiply, return 42 and finish the addition.
The second call has no pending addition. The third call uses
the saved procedure and takes its base case.

Here's a way to distinguish two implementations that
otherwise seem to do the same thing. We could keep the
procedure object permanently and overwrite its body when
we encounter the new definition. Or we could allocate a
new procedure and change what we'll find under the name
`amount`. If we only ever try `(amount 7)` *after* the
change, both designs look fine.

The binding of `old` lets us ask the question we really
care about. Did we change the object I gave you yesterday,
or did we change the object I'll give you if you come
back and ask for it today?

## Find the write

In [interpreter.lisp](../src/interpreter.lisp) follow
`install-definition`. It builds a procedure and replaces the
entry in `session-functions`. Search the rest of that function
for a write to the body of an existing procedure. Removing the
old entry from a list leaves any other references intact.

Now find `:define` and `:global` in
[machine.lisp](../src/machine.lisp). Try the following smaller
experiment in both `run.lisp cl` and `run.lisp vm`.

```lisp
(defun scale (x) (* 2 x))
(defun client (x) (scale x))
(defparameter *saved* #'scale)
(defun scale (x) (* 6 x))
(list (client 7) (funcall *saved* 7))
; live => (42 14)
```

The compiled client still has a lookup to perform. Inspect
`sbcl --script run.lisp dis "(scale 7)"`. Which instruction
would you have to change to bake the current procedure into
the caller? What list of clients would you need to find on
each replacement?

## Lab · Replace a macro

Revisit the saved chunk from [Chapter 18](18-expansion.md).
Define a macro that emits the number 2. Define a function that
calls it, change the macro to emit 6, then call the function.
Try the direct evaluator and the VM. The direct evaluator can
expand a form as it encounters it. The VM can already have a
`CONST` in the calling chunk. Recompile the client and compare
again. Sketch which of these dependencies a file loader could
find merely by examining global call instructions.

[Next · Saving a graph](71-images.md) · [Contents](../README.md)
