# 77. The second build

How many of its own definitions can our compiler compile?
All of them. That's a fairly short answer to a question
that took us quite a while to ask.

Suppose I show you a stack of instructions and tell you it's
a compiler. You'd be entitled to ask me to run it. Suppose
I do, and it compiles `(+ 1 2)`. You might reasonably ask
which compiler I ran. I have two of them lying about.

Let's put the original one out of reach and ask the new
one to build another copy of itself. Save the instructions
from both builds. We'll want to compare them, and we'll
want to run the programs they describe.

```sh
sbcl --script tests/bootstrap-tests.lisp
```

Find the two lines reporting identical listings. One uses
mark and sweep and the other uses copying. Read the collection
counts as well. Selecting a collector and never filling the heap
would make a rather poor test of it.

## Cross out the old compiler

Open [the driver](../src/bootstrap.lisp) beside
[the test](../tests/bootstrap-tests.lisp). Keep the three
source files fixed. Put a new sheet of paper on the desk
each time you see `boot-install`.

| Machine | How it acquired the three programs | What it produces |
| --- | --- | --- |
| Seed | Chapters 1–27 read and compile the files | Listings A |
| First rebuild | Assemble A and run the definitions in an empty guest | Listings B and test answers |
| Second rebuild | Assemble B in another empty guest | Test answers again |

The test temporarily replaces the original `read-next` and
`compile-form` with functions that signal an error. Now
`boot-build` can only request character codes, invoke the
guest reader, ask `b-prepare` to expand and lower the forms,
and invoke `b-compile`. Follow one such call through
`run-expander`. We already knew how to call a guest procedure
with source data as arguments. Its name is a souvenir of the
problem for which we first needed that operation.

Compare A and B structurally. Include every nested function,
lexical address, constant and branch target. We currently get
49 top-level definitions. The count includes the reader and
evaluator. Add a helper and it should change. The equality is
what matters. It would be easy to write a compiler that always
produced the same empty list. Try installing that list.

It's easy to get lost in the family tree here, so follow
just one function, `b-if`. In the seed machine its body
was compiled by the compiler we wrote in Common Lisp in
Part IV. When that body runs, it helps compile all the
conditionals in the guest compiler, including the ones
that decide which sort of expression we're looking at.

On the next sheet of paper, the code that runs when we
call `b-if` is code that our guest compiler produced.
That's the interesting change of generation. If we'd
kept loading the three source files with `heap-file`
before each test, we could have got the right answers
every time and never once run the compiler we built.

## Run something whose answer we know

Let's bring back the scorekeeper. This time we'll put the
arithmetic in a named function and keep the scoring rule
in a variable. On the way to 42 we have to get both lookups
right. Follow `f` and `add-one` separately.

```lisp
(defun add-one (x) (+ x 1))
(let ((f (lambda (x) (add-one x))))
  (funcall f 41))
; boot => 42
```

The marked examples let us try small programs using the seed.
The rebuild suite separately runs both products on recursive
functions, closures, malformed input, macro expansion and the
simplifier. It checks results against independent expectations
and compares the two collectors' listings. A program under
test gets its own execution heap with collection forced at
allocation points. It can't accidentally call a compiler helper
left over from building it.

## Who is still doing work?

| Service | Owner after the rebuild |
| --- | --- |
| Token boundaries, numbers, lists, quotation, templates | Guest reader |
| Lexical lookup, explicit closures, application, macro expansion | Guest evaluator and expander |
| Lowering, lexical addresses, evaluation order, branches and function listings | Guest front end and compiler |
| Opcode encoding, constant pools, VM dispatch and control stack | Our Common Lisp code running in SBCL |
| Pair, frame and closure allocation and collection | Our bounded heap and collectors, backed by host arrays |
| File I/O, character conversion, symbol interning, primitive arithmetic, diagnostics and storage for the implementation | Host services |
| Classes, generic functions, conditions and restarts | Earlier direct interpreter, outside the rebuilt language |

See the [implementation inventory](../PLAN.md) for the language
boundaries. We have a self-compiling front end for a small
Lisp-2. The larger ANSI Common Lisp project still runs the
original simplifier unchanged. The smaller language runs the
version with an explicit budget. Neither result says we can
turn off SBCL.

## One last experiment

Return to the first page. Replace `(funcall f 41)` with `(f 41)`,
then supply a global definition for `f` that subtracts one.
What would have to change for the answer to go back to 42?
Look for the decision in `b-eval` and `b-call`. Does either ask
the reader how many namespaces we have? Check your guess against the
instruction listing.

```lisp
(defun f (x) (- x 1))
(let ((f (lambda (x) (+ x 1))))
  (list (f 41) (funcall f 41)))
; boot => (40 42)
```

Both calls have a `GLOBAL` instruction. Only one loads the
variable from the frame. Which name follows each `GLOBAL`?

The first time through, we could answer that question by
pointing at a line in our implementation. Now we can change
that line in the language it implements, ask it to rebuild
itself, and see whether we still agree with it.

[Roadmap](../ROADMAP.md) · [Contents](../README.md)
