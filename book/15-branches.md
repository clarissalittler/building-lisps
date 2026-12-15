# 15. The branch whose address we don't know

Our machine can follow a straight line of instructions. That
was convenient when we wanted both the sum and the difference
before multiplying. It poses a small problem for `if`. Somewhere
in the middle of that line we'll have to say “skip ahead to the
other branch.” How far ahead? We've only just started writing
the first branch.

Let's revive the calculator's favourite way of detecting an
unwanted evaluation. Watch for the instruction that would
take the car of 17.

```lisp
; step
(if nil (car 17) 42)
; vm => 42
```

The compiler has done something the evaluator in Chapter 2 went to
considerable trouble to avoid. It has visited both branches of the
`if`. There's even an instruction for calling `car` with the integer
17. Step through the program. Which offsets actually execute?

There are two walks to distinguish. If I ask the compiler about
`(car 17)`, it can tell me how to look up `car`, how to supply 17
and how to make a call. It can write all that down without ever
trying to take the car of an integer. Whether the machine will
*get to* those instructions is a question about the program
counter.

With `nil` written right there in the source we might reasonably
wonder why the compiler bothers. Replace it with `(< x 0)` in a
function we'll call a hundred times. We need one piece of code
that can make a hundred separate decisions. We'd like both
possible routes through it to end with the answer in the same
place. Otherwise the next instruction would have to know which
route we'd taken.

## Give every expression the same job

Write a compiler for integers, `nil`, `t`, quotation and ordinary
calls. Start by writing down its contract.

> On normal completion, the instructions for an expression leave its
> results in the result register. They leave the operand stack they
> found on entry intact.

Take the subtraction in Chapter 14's multiplication. On entry
to the subtraction, the stack already contains a 5 and the
function for multiplication. The instructions for subtraction
may use as much additional stack as they like. When they finish,
we need precisely that 5 and that function back, with 6 in the
result register. This is why we can compile a subtraction
without knowing who wants the answer.

For a literal, emit `CONST`. For quotation,
emit `CONST` with the quoted object. For a named primitive call,
emit `GLOBAL` with the name and then `PUSH`. Compile each argument
from left to right, following each by `PUSH`. Finally emit `CALL`
with the argument count.

Try this little host function in `work/my.lisp`. Supply `emit-atom`
yourself. Give it the chunk and the expression. Handle quoted forms
in the first branch too.

```lisp
(defun emit-simple (code x)
  (if (or (atom x) (eq (car x) 'quote))
      (emit-atom code x)
      (progn
        (emit code :global (car x))
        (emit code :push)
        (dolist (arg (cdr x))
          (emit-simple code arg)
          (emit code :push))
        (emit code :call (length (cdr x))))))
```

Add one `RETURN` **after** compiling the entire input. If you emit
one at the end of every recursive call to `emit-simple`, the first
argument will be an impressively effective way to terminate a program.

```lisp
(list '(+ 1 2) (+ 1 2) (list))
; vm => ((+ 1 2) 3 NIL)
```

## Work out the destination

Get the opening program's listing.

```sh
sbcl --script run.lisp dis '(if nil (car 17) 42)'
```

```text
0000  00 00 00  CONST NIL
0003  07 18 00  IF-NIL 24
0006  03 01 00  GLOBAL CAR
0009  01 00 00  PUSH
0012  00 02 00  CONST 17
0015  01 00 00  PUSH
0018  04 01 00  CALL 1
0021  06 1B 00  JUMP 27
0024  00 03 00  CONST 42
0027  05 00 00  RETURN
```

The executed offsets are 0, 3, 24 and 27. The branch target is
absolute. At the instant we emit `IF-NIL`, how do we know that the
other branch starts at 24? We could write a second function that
predicts the size of the code for every possible form. Think for a
moment about keeping that function up to date.

Instead, leave a hole. `emit` can write a zero field and tell us
where it put the instruction. `patch` overwrites that field with the
current length of the byte vector. This technique is called
*backpatching*. Here are the two places where we use it.

```lisp
(emit-simple code test)
(let ((no-branch (emit code :if-nil)))
  (emit-simple code yes)
  (let ((join (emit code :jump)))
    (patch code no-branch)
    (emit-simple code no)
    (patch code join)))
```

Build your `if` case around that fragment. At execution `IF-NIL`
looks at the primary value and replaces the already advanced program
counter if it's false. `JUMP` does it unconditionally. Neither needs
to touch the operand stack.

## Lab · An especially unhelpful first test

Delete the unconditional jump and its patch. The opening example
still works. Write a second example that reveals the bug.

```lisp
(list (if 0 42 99) (if nil 99 42) (if nil 42))
; vm => (42 42 NIL)
```

The zero is true. Without that jump, we compute 42 and then cheerfully
replace it with 99. The last call also checks that the absent alternative
is compiled as `nil`.

Finally, add `progn`. The compiler emits its expressions in order.
Each replaces the previous results. An empty `progn` needs one
instruction of its own. Otherwise it inherits whatever results happened
to be lying around.

```lisp
(list 19 (progn) (progn 2 3) (if t (if nil 1 20) 0))
; vm => (19 NIL 3 20)
```

Compare your answer to `compile-sequence` and `compile-if` in
[compiler.lisp](../src/compiler.lisp). There, `put-op` and `land` use a
dynamically bound output chunk. We're about to need a second chunk
while still writing the first.

Save the listing you made for the `if`. Our [last compiler](76-guest-compiler.md)
will have lists and arithmetic available when it generates a branch.
Can you compute the target without changing an instruction you've
already emitted?

[Next · How far away is x?](16-frames.md)
