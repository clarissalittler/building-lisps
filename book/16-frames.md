# 16. How far away is x?

So far, asking where to go next has meant asking for a byte
offset in the program in front of us. A function call takes
us into a different piece of code altogether. We have to get
there with the right variables and get back with an answer.

Let's give the addition below one number from each side of
the call. The caller supplies 2 as an argument. Where will
the machine find the 40?

```lisp
; step
(let ((x 40)) ((lambda (y) (+ x y)) 2))
; vm => 42
```

Step until the next instruction is `TOP 0024 CALL 1`. The operand
stack contains 2 and a closure. Take one step. The next instruction
is at byte **zero**. Our machine has apparently gone backwards.
Where is the address it needs in order to come home?

Look at the control stack. It says `RETURN → TOP 27`. The argument 2
is now in the argument list, the operand stack is empty, and the
lexical environment contains two vectors.

It would be quite easy to draw a single arrow from the lambda
back to `TOP` and think we'd accounted for everything. After
all, `TOP` is where we go to find `x`, and `TOP` is also where we
go when we're finished adding. In this example we happen to
have called the function in the place where we made it.

Now imagine returning the function to somebody else and letting
*them* call it. We still have to go back to its birthplace to
find `x`. We owe the answer to the new caller. The two arrows
can point in quite different directions. We'll put one in the
closure and the other on the control stack. If you forget which
is which, ask when we could first have known the destination of
each arrow.

## Replace a question with a pair of integers

Draw the following picture immediately after the `STORE` in the
lambda's prologue.

```text
Current activation           slot 0
    depth 0, lambda frame     [  2 ]     y
    depth 1, outer frame      [ 40 ]     x

Suspended caller             next instruction
    TOP                       27       RETURN
```

The interpreter used to ask an association list for `x` every time
it reached that name. The compiler has enough information to ask once.
Compile a lexical reference into a pair `(distance . index)`. Count
outward by function frames, starting at zero, then select a slot.
Disassemble the example. You'll find these two loads.

```text
0015  08 02 00  LOAD (1 . 0)
0021  08 03 00  LOAD (0 . 0)
```

`let` creates new bindings. In this implementation it doesn't create
a function frame. Assign a distinct slot to each lexical binding in
the chunk, even when the source reuses the same name. We can worry
about reusing storage once we've established who can see it.

Write `reserve-slot`. Return the current nesting level and the old
slot count, then increment the count. Save this **absolute** location
under the variable name in the compiler's layout. At each use subtract
the binding's level from the current level. The result is the distance
we'll need at run time.

## Getting there and back

A function has two lives in our implementation. Compiling a lambda
builds a child chunk with its own slot count, parameter instructions,
body and final `RETURN`. Running `CLOSE` pairs that fixed chunk with
the **current** list of frame vectors. Two calls which manufacture
adders can share all their code and still remember different numbers.

```lisp
(defun adder (n) (lambda (x) (+ x n)))
(let ((one (adder 1)) (two (adder 2)))
  (list (funcall one 40) (funcall two 40)))
; vm => (41 42)
```

Implement `enter-procedure` in [machine.lisp](../src/machine.lisp)
with this checklist. First remove the pending call and its arguments
from the operand stack. The saved caller needs whatever is left beneath
them. Its `pc` already points past the call.

1. Push a return record containing the caller's registers.
2. Allocate a new vector of the size specified by the callee's chunk.
3. Prepend that vector to the environment **saved in the closure**.
4. Give the callee its argument list, the caller's dynamic bindings,
   an empty operand stack and a program counter of zero.

The results belong to the machine. When `RETURN` restores the saved
registers, it leaves the callee's results alone. Try putting the results
in the saved registers as well. Which answer does your adder return now?

## Lab · How much copying is too much?

Suppose I make a closure halfway through a `let*` and keep
filling in the frame afterwards. A later binding might have
the very same name as one the closure uses. Do I need to
give the closure a private copy of the frame as it stood
at the moment I made it?

```lisp
(let* ((x 1)
       (f (lambda () x))
       (x 2))
  (list (funcall f) x))
; vm => (1 2)
```

The outer frame has three slots, in order `x`, `f` and `x`. The
body of `f` has already been compiled with the address `(1 . 0)`.
It can share the entire vector, including the last slot it will never
read. That's a convenient consequence of having settled the meaning
of the name before we ran anything.

```lisp
(let ((n 40))
  (let ((inc (lambda () (setq n (+ n 1))))
        (see (lambda () n)))
    (funcall inc)
    (funcall inc)
    (funcall see)))
; vm => 42
```

Make `CLOSE` copy the vectors in its environment with `copy-seq`.
The first test still works. The second gives 40. The location
containing `n` must be shared. Restore the shared vectors and run
`sbcl --script run.lisp vm < examples/counter.lisp`. You should get
`(11 12 12 20)`.

This representation keeps a whole frame alive for a closure that uses
one element. Draw the frame that would be retained if a function also
had a very long list as a temporary. How would you compile the closure
so it could keep just `n` without breaking the second test?

## Local functions

Read `compile-locals` in [compiler.lisp](../src/compiler.lisp).
Allocate all function slots before compiling any definition. Compile
`labels` bodies with the new layout and `flet` bodies with the old one.
At execution, store the closures in the reserved slots. The closures
can share a frame while some of its slots are still empty. By the time
the first call runs we've filled them all.

```lisp
(labels ((turn-left (n) (if (= n 0) 'left (turn-right (- n 1))))
         (turn-right (n) (if (= n 0) 'right (turn-left (- n 1)))))
  (turn-left 5))
; vm => RIGHT
```

This time the cycle is easy to spot. A vector contains a closure whose
environment contains the vector. The short closure printer is still
earning its keep.

[Next · What a call costs](17-calls.md)
