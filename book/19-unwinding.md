# 19. An answer in transit

Imagine closing a file on the way out of a computation.
We've worked out the answer, and we have a little more Lisp
to run before we can deliver it. Where do we put the answer
while the cleanup uses the result register?

We'll keep the file out of it. Give the cleanup the smallest
job that will expose the problem. Have it leave a different
number in the register.

```lisp
; step
(catch 'stop
  (unwind-protect (throw 'stop 42)
    7))
; vm => 42
```

Go to the instant just before `RESUME`. The result register says
`(7)`. Somewhere in this machine we had better have written down 42.

The control stack says `RESUME transfer (42) / CATCH → TOP 33`.
Take one step. The next instruction is at 33, both control records
are gone, and the result is back. Let's work out what it took to make
that happen.

There are two perfectly reasonable claims on the result
register. The protected computation has an answer to deliver,
and the cleanup is an ordinary piece of Lisp that expects to
use the machine while it's running. We could forbid cleanups
from using that register. Try compiling even `(+ 3 4)` with
that restriction.

It seems kinder to let the cleanup have the whole machine.
First we'll write down what we were about to do. In this
example it's “take 42 to the catch for `stop`.” If the cleanup
finishes normally we'll pick up that instruction where we
left off. If it decides to throw somewhere else, we'll have
to be prepared to abandon even an escape in progress.

## The destination is more than a program counter

Suppose we simply set the program counter to the instruction
after the `catch`. What would be on the operand stack when
we got there? Here's a throw that ought to interrupt one
function call while letting another finish.

```lisp
(list 1 (catch 'stop (+ 9 (throw 'stop 2))) 3)
; vm => (1 2 3)
```

Just before entering `catch`, the machine has already saved the
function `list` and its first argument. Farther in, there's also
an addition waiting for a second argument. The throw has to forget
about the addition while remembering the list.

Write `save-point`. Save a copy of the register structure with the
destination address in its `pc` field. For the operand stack, save
the current list pointer. Our pushes and pops replace the head
pointer and leave the original spine alone. The saved registers also
tell us which chunk, lexical frames, remaining arguments and dynamic
bindings to use. Keep the actual variable cells shared. A nonlocal
exit doesn't undo assignment.

For `catch`, tag the saved record with the primary result of evaluating
the tag form. For `block`, allocate a fresh token, store it in a hidden
lexical slot, and tag the record with that token. Compile `return-from`
to `ESCAPE` with the address of the slot. Compile `throw` by saving
its evaluated tag on the operand stack, evaluating the result and
emitting `THROW`.

```lisp
(block done
  (let ((leave (lambda () (return-from done 42))))
    (block done (funcall leave))
    99))
; vm => 42
```

The lookup for the destination has two stages. `ESCAPE` loads the
token selected by lexical scope. The running machine looks for that
particular active block record. With `THROW`, the nearest active
catch with an `eq` tag wins. Once the destination is known both
operations have the same problem.

## A small program for unwinding

Here is the opening example's listing with the bytes elided.

```text
 0  CONST STOP
 3  CATCH 33
 6  PROTECT 24
 9  CONST STOP
12  PUSH
15  CONST 42
18  THROW
21  FINISH
24  CONST 7
27  RESUME
30  LEAVE
33  RETURN
```

On normal completion, `FINISH` removes the protect record, saves the
ordinary results in a resume record and starts the cleanup at 24.
`RESUME` restores those results. `LEAVE` removes the catch.

On a throw, find the destination record **before** dismantling the
stack. Make a transfer containing a pointer to that record and the
complete list of results. In `carry` take records off the stack one
by one.

* At the destination, restore its saved registers and the transferred
  results.
* At a protect record, restore the cleanup's registers, push a resume
  record holding the transfer, and return to the ordinary instruction
  loop.
* Otherwise, discard the record and continue searching.

At `RESUME`, if the saved object is a transfer, continue unwinding.
In our example neither 21 nor 30 runs. Try replacing the throw with
42 and compare the executed addresses.

## Lab · Can a cleanup borrow the unwinder?

```lisp
(catch 'outer
  (unwind-protect (throw 'outer 42)
    (catch 'inner (throw 'inner 7))))
; vm => 42
```

The inner throw completes while the outer transfer is still pending.
Its destination sits above the outer resume record. The old transfer
is waiting when we get to `RESUME`. Now move the destination below
that record.

```lisp
(catch 'outer
  (unwind-protect (throw 'outer 42)
    (throw 'outer 7)))
; vm => 7
```

The new transfer crosses and discards the saved one. This is why
a single pending-transfer variable would have been inconvenient.
There can be several pending transfers, and the control stack already
records their order.

## Get the dynamic bindings right

There's one more order of events we can get wrong. Should
we restore all the old special bindings as soon as we find
the destination? Put a cleanup on each side of a new binding
and let each report the value it sees on the way out.

```lisp
; step
(let ((depth 0) (log nil))
  (declare (special depth))
  (list (multiple-value-list
         (catch 'done
           (unwind-protect
               (let ((depth 1))
                 (declare (special depth))
                 (unwind-protect (throw 'done (values 4 5))
                   (setq log (cons depth log))))
             (setq log (cons depth log)))))
        log depth))
; vm => ((4 5) (0 1) 0)
```

In the replay, find both `RESUME` instructions. The first cleanup
still has access to the binding of 1. When `carry` restores the
outer cleanup's snapshot the binding of 0 is visible again. Both
snapshots share the slot for `log`. Copying the slot contents instead
of sharing them would erase part of the evidence.

Finally replace the protected expression with `(car 1)`. That is
an error, yet we still owe the program its cleanup. In [machine.lisp](../src/machine.lisp)
`vm-step` converts an instruction error into a transfer with a failure
and no destination. At the bottom of the stack we signal the error
to the host. A cleanup that escapes elsewhere can still supersede it.
The [machine tests](../tests/machine-tests.lisp) use a persistent
session to inspect the evidence after the error.

[Next · Three answers to the same question](20-comparison.md)
