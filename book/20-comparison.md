# 20. Three answers to the same question

We've built enough machinery that it would be nice to see it do
something besides demonstrate the necessity of the machinery.

I've kept two programs for the occasion. The little interpreter
from Chapter 5 will tell us whether a closure still remembers
the right binding of `x`. The simplifier will tell us whether
we can leave a computation halfway through and still put the
budget back. Let's run each file twice without changing a
character of it.

```sh
sbcl --script run.lisp cl < examples/tower.lisp
sbcl --script run.lisp vm < examples/tower.lisp
sbcl --script run.lisp cl < target/simplify.lisp
sbcl --script run.lisp vm < target/simplify.lisp
```

The first two runs print 42. The second two print the same list.

```text
(((+ X 6) 2) (NIL EXHAUSTED) (X 2) 0)
```

Now run `make test`. The [comparison function](../tests/session-tests.lisp)
runs trusted examples through the original interpreter, the compiler
and machine, and SBCL itself. It collects all the results from the
last form. The [simplifier test](../tests/target.lisp) goes further.
It keeps the environments alive and calls the functions again with
different inputs. A broken implementation of special variables might
get the first call right and leave the second one a nasty surprise.

If the second implementation had been a translation of the
first, line for line, I'd have rather little confidence in this
experiment. In fact the two implementations have had to solve
some of the same problems in quite different ways. When the
budget runs out, one borrows a host `throw`. The other goes
looking through control records we built ourselves. Agreement
on the exhausted case is particularly interesting because the
two routes back to the caller have so little in common.

On the other hand, suppose both gave us the wrong answer
for a variable spelled with a mixture of upper and lower case.
Where would you look first?

## What are we comparing?

The machines agree on these examples. They share the reader,
the parameter parser and a number of primitive functions. If we make a
mistake in the reader, both guest implementations can agree on exactly
the wrong program. That's one reason to include the host's own reader
and evaluator in the comparison. Another is that my recollection of
what a Common Lisp operator does has occasionally been improved by
asking Common Lisp.

But SBCL doesn't know the answer to every question we can ask.
Two implementations that produce different fresh symbols on a call
to `gensym` have done what we asked. Compare the relation between
two results inside each implementation instead.

```lisp
(let ((a (gensym 0)) (b (gensym 0)))
  (list (eq a a) (eq a b) (eq a 'g0)))
; vm => (T NIL NIL)
```

Similarly, we can test a captured location by writing through one
closure and reading through another. Comparing the printed
representations of closures would tell us very little.

```lisp
(multiple-value-bind (read-it change-it)
    (let ((x 20))
      (values (lambda () x) (lambda (v) (setq x v))))
  (list (funcall read-it) (funcall change-it 42) (funcall read-it)))
; vm => (20 42 42)
```

## Count the work

Run this from the repository root.

```sh
sbcl --script tools/count.lisp examples/tower.lisp target/simplify.lisp
```

The [counter](../tools/count.lisp) decodes the instruction at the
current address, increments the corresponding count, measures the
control stack and takes one step. It counts execution of the input
forms, including installing definitions. It omits library startup
and the separate machines used to expand macros. Here are my counts
with the supplied compiler.

| Input | Instructions | Peak control records | PUSH | POP | CALL | RETURN |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Interpreter in the guest | 1,358 | 24 | 438 | 21 | 179 | 32 |
| Simplifier | 1,536 | 13 | 400 | 12 | 166 | 57 |

Why aren't there 179 returns in the first row? Many calls go to
primitives. The machine never switched chunks to add two numbers,
so it didn't execute a `RETURN` to get back. Conversely, the top-level
chunk executes a `RETURN` even though no guest code called it.

The number of instructions isn't a time measurement. One `CALL`
might add two small integers. Another might append two very long
lists. Even collecting the peak above costs us a walk down the
control stack at every step. Try to resist the urge to publish a
benchmark.

## Lab · Save two instructions

Look again at the beginning of Chapter 16's disassembly.

```text
0000  CONST 40
0003  PUSH
0006  POP
0009  STORE (0 . 0)
```

Why did we put the value on the stack if the very next thing we do is
take it off again? For a parallel `let` we collect all the initializers
before installing any binding. There happens to be only one.

In a scratch copy of `compile-bindings` change the test that selects
the sequential path to this expression.

```lisp
(or (eq op 'let*)
    (and (eq op 'let) (null (cdr specs))))
```

The compiler has already emitted the initializer before it reaches
that test. With a single binding there's no second initializer that
could see the new name. Keep the `multiple-value-bind` case on its old
path. Its values are already on the operand stack.

Run the tests and count again. In a separate copy I got 1,356
instructions for the tower and 1,512 for the simplifier. All twelve
`POP` instructions disappeared from the latter. The output and peak
control depths stayed the same. I left the simpler compiler in the
repository so you can reproduce the experiment.

Try doing the same transformation after generating the byte vector.
Before you delete a single byte, find every branch whose target or
position might move. There's a good reason we made this change while
we still knew what a `let` was.

## What we've built

Start `sbcl --script run.lisp vm-repl target/simplify.lisp`. Ask for
an expansion, make a new function, and call it twice.

```lisp
; preload target/simplify.lisp
(defun affordable (tree limit)
  (multiple-value-bind (answer cost) (simplify tree limit)
    (if (eq cost 'exhausted) 'too-expensive (list answer cost))))
(list (affordable '(+ 0 (* 1 x)) 1)
      (affordable '(+ 0 (* 1 x)) 2))
; vm => (TOO-EXPENSIVE (X 2))
```

The first reader we wrote could hand us the tree `(+ 0 (* 1 x))`.
We can now pass that same object through a compiled function, a
macro-generated binding and a nonlocal exit, then carry on at the
prompt. There's still one conspicuous piece of generosity from the
host. We never once had to decide when to reclaim a cons.

Consider [the counter](../examples/counter.lisp) again. After the function that created it
returns, which objects would a collector have to find to keep the
next increment working? Start at the machine registers and draw
every pointer you would need to follow. I think that's a particularly
interesting place to start taking the next Lisp apart.

[Next · What does 13 mean?](21-words.md)
