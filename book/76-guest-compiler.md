# 76. Count in instructions, land in bytes

The evaluator we just wrote can choose a branch of an `if`
by looking at the value of its test. Our compiler has to
write instructions for both branches, put them end to end
and tell the machine how to get past one of them. We solved
this problem once by going back and changing an instruction.
This time we're writing the compiler in a Lisp that makes
it particularly easy to stick lists together.

Let's work backwards from a listing we'd be happy to produce.
Give the true branch a single constant and the false branch
a whole addition. Mark the first instruction of the addition
and the first instruction *after* it. Those are the two
addresses we'll need. Each instruction takes three bytes,
as in [Chapter 14](14-bytecode.md).

```lisp
(if nil 9 (+ 40 2))
; boot => 42
```

```sh
echo '(if nil 9 (+ 40 2))' | sbcl --script tools/bootstrap-run.lisp dis
```

Here's the interesting part of the listing, with the byte
columns left out. Each row takes three bytes, even `PUSH`.

```text
 0  CONST NIL
 3  IF-NIL 12
 6  CONST 9
 9  JUMP 33
12  GLOBAL +
15  PUSH
18  CONST 40
21  PUSH
24  CONST 2
27  PUSH
30  CALL 2
33  RETURN
```

Read the listing once from the point of view of the
machine. It gets `nil`, jumps to 12 and eventually calls
addition. Now read it from the point of view of the
person writing the instruction at 3. They know they
want to skip the 9. They also have to skip whatever
instruction we put after the 9 to get past the addition.
They don't yet know how many bytes of code will precede
this whole conditional when it's part of a larger expression.

There's one number they can calculate immediately,
though. If we slide this whole listing down the page,
the *distance* between the branch and the beginning of
the addition won't change.

## Make the jumps local first

The first compiler had an adjustable vector and a convenient
operation for patching a hole in it. We have lists. Write a
function that takes the three instruction lists for an `if`.
Have it concatenate five lists in order.

```lisp
(defun b-if (test yes no)
  (append test (b-one 'if-nil (+ 1 (b-count yes))) yes
          (b-one 'jump (b-count no)) no))
```

The false branch has to skip the true arm **and the jump**.
Its operand is initially 2. The unconditional jump skips seven
instructions. Only after we know the whole function do we
replace a distance `d` at byte offset `pc` with
`pc + 3 + 3 × d`. This gives 12 and 33. Find the second pass
in [compile-guest.lisp](../bootstrap/compile-guest.lisp).
Why does every nested function start counting from zero again?

## Give every variable an address

We can now say where to find a piece of code. Where will
that code find its data? Let's give the two arms of an
`if` a name in common, `x`, and give the addition a second
name from one frame nearer. Can we settle both lookups
before anybody has supplied a number?

```lisp
(let ((x 40))
  ((lambda (y) (if y (+ x y) x)) 2))
; boot => 42
```

After expansion the outer `let` is another lambda call.
Inside the inner lambda, our compile-time environment starts
with `((Y) (X))`. Searching for `x` yields `(1 . 0)`.
Searching for `y` yields `(0 . 0)`. What makes that last
search work even though slot number zero looks suspiciously
like failure to a C programmer?

Implement `b-prologue`. Emit `ARGUMENT` and `STORE` for every
parameter, then `END-ARGS`. Add a body and a `RETURN`. A `CLOSE`
instruction carries that nested listing. The runtime supplies
the parent frame at the moment `CLOSE` runs. Compare the
index card from Chapter 75 with the two fields of this closure.

For a named call, push the result of `GLOBAL`, evaluate and push
the arguments left to right, then emit `CALL` with the argument
count. The function name and the variable spelling can coincide.

```lisp
(defun bump (x) (+ x 1))
(let ((bump 41)) (bump bump))
; boot => 42
```

## Lab · Remove a jump

Change the extra 1 in `b-if` to 0. Work out what the opening
program returns, then run it. Try a true predicate as well.
The `boot` checks feed the same expanded forms to the evaluator
and compiler. A disagreement helps localize a bug. Agreement
can't catch a mistake in their shared expander.

`assemble-data`, the routine we needed to load an image,
turns the guest's instruction names into opcodes and writes
constant pools and byte fields. It sees no source expressions.
And our compiler is now a collection of ordinary function
definitions. How many of those definitions can it compile?

[Next · The second build](77-bootstrap.md) · [Contents](../README.md)
