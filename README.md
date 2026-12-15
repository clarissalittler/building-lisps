# Building Lisps

*A hands-on book about implementing Lisp-family languages in Common Lisp.*

[Read the interactive edition](https://clarissalittler.github.io/building-lisps/) · [Start Chapter 1](book/01-reader.md) · [Get the code](https://github.com/clarissalittler/building-lisps)

How much of Lisp do you have to write before you can write the rest
in Lisp?

I'd like to find out by doing it. We'll start with a string of
characters, `"(+ 1 2)"`, and see how much work it takes to get a 3
out of it. Once we can do arithmetic we'll give names to numbers,
then to functions. Eventually we'll have enough of Common Lisp to
write a program that takes other Lisp programs apart, does some of
their arithmetic for them and puts them back together again.

There's a small difficulty with this plan. We're going to write
the whole thing in Common Lisp. I already have a perfectly good
Lisp on my machine, and it's quite willing to add 1 and 2 for me.
How will I know when I've written a Lisp of my own?

## A small liberty we'll take with function calls

Suppose I'm keeping score. Most of the time I want to add a point.
Occasionally I discover that I've been too generous and need to
take one back. Here's how I'd add a point to a score of 41.

```lisp
(let ((score 41))
  (+ score 1))
```

The `let` gives the number a local name. If the score changes,
I can supply a different number and leave the arithmetic alone.
I'd like to be able to vary the scoring rule just as easily.
Can I give the *operation* a local name and leave the score alone?

First I need something I can give a name to. Take `(+ 41 1)`,
put an `x` where the score goes and say that whoever calls this
function will supply the `x`.

```lisp
(lambda (x) (+ x 1))
```

This gives me a function. The addition can wait until I have a
score. I'll call the function `f` for now. Here's the program
I'd like to be able to write.

```lisp
(let ((f (lambda (x) (+ x 1))))
  (f 41))
```

The Lisp we'll write in [Chapter 3](book/03-closures.md) gives us
42. Change `+` to `-` in the scoring rule and the very same call
gives us 40.

In Common Lisp, though, `(f 41)` asks for a function *named* `f`.
All our `let` did was give a *variable* named `f` a value. Unless
somebody has separately defined a function named `f`, the call fails.
Here's how to ask Common Lisp to call the value of the variable.

```lisp
(let ((f (lambda (x) (+ x 1))))
  (funcall f 41))
```

Now we've got a way to tell who's doing the work. If we can make
`(f 41)` succeed in a Lisp written in Common Lisp, somewhere in our
code we must have made a decision about where to look for `f`.
In [Chapter 4](book/04-namespaces.md) we'll find a reason to change
our minds about that decision. You'll be able to point to the line
you changed.

We'll call the Common Lisp running on our machines the *host* and
each Lisp we build with it a *guest*. We'll gradually give the guest
more of the work. By [the second build](book/77-bootstrap.md) we'll
be able to change the rule for looking up `f` in a compiler written
in the very language it compiles.

## Where to begin

I assume you've done some programming and can follow a Common Lisp
`defun`. We'll write our first reader and evaluator together. To work
along, you'll need Steel Bank Common Lisp (SBCL), a text editor and
[a copy of the code](https://github.com/clarissalittler/building-lisps).
You can start with just those. No Quicklisp or ASDF setup is required.

Before either Lisp can look up `f`, it has to pick `(f 41)`
apart into a name and a number. We'll need much the same trick
just to get a calculator to pick `(+ 1 2)` apart into a name and
*two* numbers. Let's start with the calculator.

[Begin Chapter 1 · The pair hiding in the punctuation](book/01-reader.md)

## Find your way around

The [roadmap](ROADMAP.md) gives one experiment for each part. The
[implementation notes](PLAN.md) list the operations each machine accepts.
Three programs make good landmarks if you're returning after a break.

| Carry this question | Start here | Pick it up again |
| --- | --- | --- |
| Which binding does a name denote? | [A call to f](book/04-namespaces.md) | [Macro capture](book/62-capture.md), [packages](book/68-packages.md), [guest lookup](book/75-guest-eval.md) |
| What keeps a counter alive? | [Two closures](book/03-closures.md) | [Heap roots](book/23-roots.md), [boxes](book/29-boxes.md), [the restored ring](book/72-inspector.md) |
| What remains to do after the left subtree? | [The simplifier](book/13-simplifier.md) | [Continuations](book/34-walk.md), [recovery](book/52-recovery.md), [generic functions](book/57-generics.md), [the guest rewrite](bootstrap/rewrite.lisp) |

Each example marked `; stage => answer` starts fresh. Predict the answer
first. A `; preload` line asks the test harness to load the named file.
At a guest REPL, start with that file on the command line. Shell commands
run from the repository root. The [workbench](workbench.lisp) lets you
substitute your own code for a single stage.

## Part I · What does a name mean?

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [1. The pair hiding in the punctuation](book/01-reader.md) | A reader with a cursor, comments, quotation and dotted pairs | [reader.lisp](src/reader.lisp) |
| [2. The argument we didn't evaluate](book/02-calculator.md) | A calculator with lexical bindings and selective evaluation | [core.lisp](src/core.lisp), [calc.lisp](src/calc.lisp) |
| [3. What survives a function call?](book/03-closures.md) | A Lisp-1 with mutable, shared lexical bindings | [one.lisp](src/one.lisp) |
| [4. A second place to look](book/04-namespaces.md) | A Lisp-2 with local functions and mutual recursion | [two.lisp](src/two.lisp) |
| [5. One more Lisp than we started with](book/05-tower.md) | An interpreter running inside the interpreter | [tower.lisp](examples/tower.lisp) |

## Part II · Programs that extend the language

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [6. The second form in the file](book/06-session.md) | A file runner, persistent sessions, a REPL and global definitions | [session.lisp](src/session.lisp) |
| [7. Did you mean nil?](book/07-arguments.md) | A parameter binder, `apply`, sequential bindings and assignment | [arguments.lisp](src/arguments.lisp) |
| [8. Giving the evaluator another form](book/08-macros.md) | Backquote, guest macros, expansion and fresh names | [reader.lisp](src/reader.lisp), [interpreter.lisp](src/interpreter.lisp) |
| [9. How little needs to be primitive?](book/09-library.md) | A library including `when`, `unless`, `and`, `or` and `cond` | [base.lisp](lib/base.lisp) |

## Part III · State, values and control

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [10. Who set the budget?](book/10-dynamic.md) | Dynamic binding and local special declarations | [state.lisp](src/state.lisp) |
| [11. How many answers did we get?](book/11-values.md) | Single-value contexts, multiple values and their consumers | [interpreter.lisp](src/interpreter.lisp) |
| [12. Getting out](book/12-control.md) | Lexical and dynamic exits with cleanup | [interpreter.lisp](src/interpreter.lisp) |
| [13. The simplifier](book/13-simplifier.md) | A budgeted symbolic simplifier and comparison with SBCL | [simplify.lisp](target/simplify.lisp), [tests](tests/target.lisp) |

## Part IV · A second implementation

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [14. Where were we?](book/14-bytecode.md) | A byte vector, object pool, decoder and instruction loop | [bytecode.lisp](src/bytecode.lisp), [machine.lisp](src/machine.lisp) |
| [15. The branch whose address we don't know](book/15-branches.md) | A compiler for expressions and conditional jumps | [compiler.lisp](src/compiler.lisp) |
| [16. How far away is x?](book/16-frames.md) | Lexical addresses, shared slots, closures and return records | [compiler.lisp](src/compiler.lisp), [machine.lisp](src/machine.lisp) |
| [17. What a call costs](book/17-calls.md) | Parameter prologues, dynamic bindings and multiple results | [machine.lisp](src/machine.lisp) |
| [18. A compiler that needs a running Lisp](book/18-expansion.md) | Macro expansion by compiled guest procedures | [vm-session.lisp](src/vm-session.lisp) |
| [19. An answer in transit](book/19-unwinding.md) | Pending transfers and resumable cleanup | [machine.lisp](src/machine.lisp) |
| [20. Three answers to the same question](book/20-comparison.md) | Comparative testing, instruction counts and a small optimization | [counter](tools/count.lisp), [VM tests](tests/machine-tests.lisp) |

The offline HTML edition includes recorded executions beside the examples
marked `; step`. Use the buttons or drag the slider to inspect the registers
and both stacks. The [recorder](tools/trace.lisp) gets a fresh trace from the
machine every time you build the book. For your own input try the following.

```sh
sbcl --script run.lisp dis '(- 50 8)'
sbcl --script run.lisp trace '(- 50 8)'
sbcl --script run.lisp vm < examples/tower.lisp
sbcl --script run.lisp vm < target/simplify.lisp
sbcl --script run.lisp vm-repl target/simplify.lisp
```

`dis` lists one form and its nested chunks. `trace` executes the input
and prints each pre-instruction state. The VM REPL compiles new input
one top-level form at a time. To step a machine yourself in SBCL, use
the host instructions in [Chapter 14](book/14-bytecode.md).

## Part V · Representation and garbage collection

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [21. What does 13 mean?](book/21-words.md) | Tagged words and an arena of objects | [heap.lisp](src/heap.lisp) |
| [22. Keeping one counter](book/22-counter.md) | A graph of shared state and six interactive collection traces | [recorder](tools/heap-trace.lisp) |
| [23. Where do we start looking?](book/23-roots.md) | A root walker and safe points for allocation | [heap-vm.lisp](src/heap-vm.lisp) |
| [24. Mark once, sweep once](book/24-sweep.md) | A tracing collector with a free list | [collectors.lisp](src/collectors.lisp) |
| [25. Changing an address](book/25-copying.md) | A copying collector and forwarding table | [collectors.lisp](src/collectors.lisp) |
| [26. A quotation that outlives the reader](book/26-boundary.md) | Import, export and identity across collections | [words.lisp](src/words.lisp) |
| [27. Will it fit?](book/27-pressure.md) | An allocation budget and a histogram of survivors | [pressure.lisp](examples/pressure.lisp) |

```sh
sbcl --script run.lisp heap sweep 30 < examples/pressure.lisp
sbcl --script run.lisp heap copy 160 stress < target/simplify.lisp
sbcl --script run.lisp heap copy 96 repl
```

The number is the usable capacity in objects. Each copying semispace
has that many positions. File runs read standard input and print a
report to standard error. Use `stress` to collect before each nonempty
allocation request. Use `repl` for a persistent session. In the HTML
edition, try changing the root in Chapter 22 before stepping through
each collector.

## Part VI · Closure conversion, escape analysis and proper tail calls

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [28. A variable nobody reads](book/28-free.md) | Free-variable analysis through several levels of nesting | [conversion.lisp](src/conversion.lisp) |
| [29. One location, two functions](book/29-boxes.md) | Flat environments and shared boxes, including recursive functions | [flat.lisp](src/flat.lisp) |
| [30. Does anybody need a function object?](book/30-escape.md) | An escape analysis that removes unnecessary closures | [direct.lisp](examples/direct.lisp), [compiler](src/compiler.lisp) |
| [31. Who is waiting for the answer?](book/31-tail.md) | Tail-call instructions and a replay of two recursive descents | [recorder](tools/tail-trace.lisp) |
| [32. The last call still has obligations](book/32-barriers.md) | Dynamic binding, captured exits and cleanup across calls | [heap-vm.lisp](src/heap-vm.lisp) |
| [33. A hundred thousand handoffs](book/33-relay.md) | Mutual tail calls with `funcall`, `apply` and multiple values | [relay.lisp](examples/relay.lisp), [tests](tests/conversion-tests.lisp) |

```sh
sbcl --script run.lisp plan < examples/direct.lisp
sbcl --script tools/compare.lisp examples/keep-up.lisp examples/direct.lisp examples/tail-lab.lisp
sbcl --script run.lisp opt copy 24 < examples/relay.lisp
sbcl --script run.lisp opt sweep 160 stress < target/simplify.lisp
```

`plan` lists one optimized form. Compare it with `dis` on the same input.
`opt` takes the same arguments as `heap`, including the optional `repl`
mode. The [comparison tool](tools/compare.lisp) runs one form per file
without the guest library and reports the effect of each pass separately.
In the offline edition, try the two recursive branches in Chapter 31.
The traces are recorded from actual runs when you build the book.

## Part VII · Continuations

We take the tree walk from Chapter 13 apart, then return to the Lisp-1
of Chapter 3. This gives us a small enough language to derive a machine
from an entire evaluator. The Common Lisp subset and its control rules
stay as they were in Part VI.

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [34. While we're away on the left](book/34-walk.md) | Two new versions of the budgeted simplifier | [tree-cps.lisp](src/tree-cps.lisp) |
| [35. An evaluator that returns requests](book/35-cps.md) | Continuation-passing style and a trampoline | [cps.lisp](src/cps.lisp) |
| [36. Five lambdas become a machine](book/36-frames.md) | Defunctionalization and a CEK machine you can step by hand | [cek.lisp](src/cek.lisp) |
| [37. Hand the rest to the program](book/37-callcc.md) | First-class continuations with `call/cc` in both evaluators | [control tests](tests/control-tests.lisp) |
| [38. Return again](book/38-again.md) | Repeated invocation, shared state and an interactive replay | [rewind.lisp](examples/rewind.lisp), [recorder](tools/cek-trace.lisp) |
| [39. What happens to the cleanup?](book/39-wind.md) | `dynamic-wind` on exit and re-entry | [winders.lisp](src/winders.lisp), [experiment](examples/wind.lisp) |
| [40. Let a failure choose the next answer](book/40-search.md) | Backtracking search in guest Lisp | [search.lisp](examples/search.lisp) |

```sh
sbcl --script run.lisp cps '(+ 2 (call/cc (lambda (out) (* 100 (out 40)))))'
sbcl --script run.lisp cek < examples/rewind.lisp
sbcl --script run.lisp cek < examples/wind.lisp
sbcl --script run.lisp cps < examples/search.lisp
sbcl --script tools/cek-trace.lisp n again log < examples/rewind.lisp
```

Each command reads one form. In the offline book, jump to **Capture**
in Chapter 38. Compare the saved continuation with the one active
one step after each **Jump**. Chapter 39 adds the active wind depth.

## Part VIII · Effects and concurrency

The CEK machine learns to capture a portion of the stack. After Chapter 42,
we can do the rest in guest Lisp, including the choice of who runs next.

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [41. How much of the rest?](book/41-reset.md) | Delimited continuations with `shift` and `reset` | [effects.lisp](src/effects.lisp), [split.lisp](examples/split.lisp) |
| [42. Who answers this request?](book/42-handlers.md) | Deep effect handlers and reusable resumptions | [machine](src/cek.lisp), [tests](tests/effect-tests.lisp) |
| [43. All the answers](book/43-choices.md) | A handler for nondeterministic choice | [choices.lisp](examples/choices.lisp) |
| [44. A conversation in two directions](book/44-coroutines.md) | Coroutines and a search you can suspend | [coroutines.lisp](lib/coroutines.lisp), [search](examples/one-at-a-time.lisp) |
| [45. Whose turn is it?](book/45-scheduler.md) | Round-robin scheduling | [queues.lisp](lib/queues.lisp), [two jobs](examples/round-robin.lisp) |
| [46. Waiting for someone](book/46-channels.md) | Spawning tasks and synchronous channels | [scheduling.lisp](lib/scheduling.lisp) |
| [47. The missing message](book/47-pipeline.md) | A pipeline and a replay of a deadlock | [pipeline.lisp](examples/pipeline.lisp), [recorder](tools/task-trace.lisp) |

```sh
sbcl --script run.lisp effects < examples/split.lisp
sbcl --script run.lisp effects < examples/choices.lisp
sbcl --script run.lisp tasks < examples/dialogue.lisp
sbcl --script run.lisp tasks < examples/one-at-a-time.lisp
sbcl --script run.lisp tasks < examples/pipeline.lisp
sbcl --script tools/task-trace.lisp < examples/stalled.lisp
```

Each command takes one form. In the offline book, compare the two
**Resume** events in Chapter 41. In Chapter 47, switch from two
inputs to one. Which turns can still run after the source has finished?

## Part IX · Conditions, restarts and debugging

We return to the Lisp-2 interpreter. When the simplifier runs out of
rewrites, we'll let the caller or a person at the keyboard decide how
to proceed. The bytecode and heap machines retain their Part VI subset.

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [48. What went wrong?](book/48-conditions.md) | Condition objects, inheritance and readers | [conditions.lisp](src/conditions.lisp) |
| [49. Who wants to know?](book/49-signaling.md) | Dynamic handler groups, signaling and declining | [interpreter.lisp](src/interpreter.lisp) |
| [50. Before and after cleanup](book/50-handling.md) | `handler-case`, deferred clauses and normal returns | [condition tests](tests/condition-tests.lisp) |
| [51. An offer with a lifetime](book/51-restarts.md) | Restart identity, lookup and invocation | [restarts.lisp](src/restarts.lisp) |
| [52. Keep the work we've done](book/52-recovery.md) | `restart-case` and three repair policies | [recover.lisp](target/recover.lisp), [policies](examples/recovery.lisp) |
| [53. A debugger of our own](book/53-debugger.md) | A live guest debugger and an offline replay | [debugger.lisp](src/debugger.lisp) |

```sh
sbcl --script run.lisp repl target/recover.lisp < examples/recovery.lisp
sbcl --script run.lisp debug target/recover.lisp
```

At `cl>` type `(trial '(+ (* 1 x) (* 2 3)) 1)`. At `debug>` try
`where`, `bindings` and then `(add-budget 1)`. Run the same trial
again with `(return-partial)` or `(abandon)`. Ctrl-D exits at `cl>`.

## Part X · Objects and generic functions

We build a subset of CLOS in the direct interpreter. Conditions and ordinary
instances share a class table. The final experiment changes the behavior of
a running simplifier by adding a method to a generic function it already uses.

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [54. One name, two readers](book/54-classes.md) | Classes and instances shared with Part IX | [classes.lisp](src/classes.lisp) |
| [55. A place for a value](book/55-slots.md) | Captured defaults, accessors and initialization | [objects.lisp](src/objects.lisp) |
| [56. Which parent comes first?](book/56-precedence.md) | Class precedence and inherited slots | [ordering tests](tests/object-tests.lisp) |
| [57. A function with several bodies](book/57-generics.md) | Generic functions and multiple dispatch | [methods.lisp](src/methods.lisp) |
| [58. Which argument wins?](book/58-order.md) | Argument precedence and `eql` specializers | [method comparison](src/methods.lisp) |
| [59. Who calls the next method?](book/59-combination.md) | Standard method combination and `call-next-method` | [combination.lisp](src/combination.lisp) |
| [60. Add a method while the program runs](book/60-cache.md) | Cache invalidation with a replay | [strategies.lisp](target/strategies.lisp), [recorder](tools/dispatch-trace.lisp) |
| [61. Ask the generic function](book/61-metaobjects.md) | An introduction to the metaobject protocol | [guest inspector](examples/inspect-methods.lisp) |

```sh
sbcl --script tools/dispatch-trace.lisp
sbcl --script run.lisp repl target/strategies.lisp
```

At `cl>` try `(funcall *simplifier* *tree* *policy*)`. Paste the
[folding method](examples/install-fold.lisp) and repeat the same
call. The right product becomes 6. Use `(dispatch-counts *simplifier*)`
to inspect hits, misses and entries.

## Part XI · The design space of macros

Start with one caller, one temporary and two different definitions of
`credit`. In the offline book change the caller's bindings in Chapter 62
and compare the five expansions. Then take apart the two Lisp-1
expanders and bring the environment question back to Common Lisp.

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [62. Whose name is it?](book/62-capture.md) | A binding experiment with five designs | [three macros](examples/capture.lisp), [recorder](tools/macro-trace.lisp) |
| [63. Carry an environment with the form](book/63-closures.md) | Syntactic closures, renaming and intentional capture | [syntax.lisp](src/syntax.lisp), [example](examples/sealed.lisp) |
| [64. Patterns that remember bindings](book/64-rules.md) | A small hygienic `syntax-rules` expander with repetition | [rules.lisp](src/rules.lisp), [example](examples/hygiene.lisp) |
| [65. Asking the caller's environment](book/65-environments.md) | Local, symbol and compiler macros with `&environment` and `&whole` | [expansion.lisp](src/expansion.lisp) |
| [66. Five values for one place](book/66-places.md) | `setf` expanders, `incf` and swapping two places | [places.lisp](src/places.lisp), [swap](examples/swap.lisp) |
| [67. When does the macro exist?](book/67-phases.md) | An in-memory file compiler, `eval-when` and reader macros | [phases.lisp](src/phases.lisp), [source file](examples/phase-demo.lisp) |

```sh
sbcl --script run.lisp cl < examples/capture.lisp
sbcl --script run.lisp expand < examples/sealed.lisp
sbcl --script run.lisp expand < examples/hygiene.lisp
sbcl --script run.lisp syntax < examples/hygiene.lisp
sbcl --script run.lisp cl < examples/place.lisp
sbcl --script run.lisp vm < examples/place.lisp
sbcl --script run.lisp file < examples/phase-demo.lisp
```

`expand` and `syntax` take one Lisp-1 form. `file` processes a stream of
Common Lisp forms and loads the resulting bytecode into a fresh VM.
It prints the last form's values. The [implementation notes](PLAN.md)
describe the limits of each path.

## Part XII · A living system

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [68. Whose X is it?](book/68-packages.md) | Package tables in the direct reader | [live.lisp](src/live.lisp) |
| [69. How much of a file ran?](book/69-loading.md) | Incremental installation and failure experiments | [live-load.lisp](tools/live-load.lisp) |
| [70. Can a function replace itself?](book/70-redefinition.md) | An old closure and a new function binding | [revision.lisp](examples/revision.lisp) |
| [71. Save the ring](book/71-images.md) | Graph serialization and relocation in the linked-frame VM | [image.lisp](src/image.lisp) |
| [72. Two paths to one binding](book/72-inspector.md) | A snapshot inspector for cycles and shared environments | [image driver](tools/image.lisp), [ring](examples/ring.lisp) |
| [73. How big is an integer?](book/73-foreign.md) | Checked conversion at a C call | [words.lisp](src/words.lisp) |

```sh
sbcl --script tools/live-load.lisp examples/original.lisp examples/revision.lisp
d=$(mktemp -d)
sbcl --script tools/image.lisp save "$d/ring"
sbcl --script tools/image.lisp restore "$d/ring"
```

Follow both closures to @4 in the offline inspector. The image contains
one reachable graph. Only restore trusted files.

## Part XIII · The second build

| Chapter | What you'll build | Worked source |
| --- | --- | --- |
| [74. Who read the reader?](book/74-guest-reader.md) | A reader over character codes | [read-guest.lisp](bootstrap/read-guest.lisp) |
| [75. Three things a closure needs](book/75-guest-eval.md) | An evaluator, applicator and macro expander | [eval-guest.lisp](bootstrap/eval-guest.lisp), [simplifier](bootstrap/rewrite.lisp) |
| [76. Count in instructions, land in bytes](book/76-guest-compiler.md) | A compiler written in its own input language | [compile-guest.lisp](bootstrap/compile-guest.lisp) |
| [77. The second build](book/77-bootstrap.md) | Two generations of the front end on both heaps | [driver](src/bootstrap.lisp), [tests](tests/bootstrap-tests.lisp) |

```sh
sbcl --script tools/bootstrap-run.lisp read examples/scope.lisp
sbcl --script tools/bootstrap-run.lisp run lib/base.lisp bootstrap/rewrite.lisp
sbcl --script tests/bootstrap-tests.lisp
```

The [runner](tools/bootstrap-run.lisp) also accepts `expand` and `dis`.
With no paths, it reads standard input. The rebuilt language is the
smaller Lisp-2 described in [Chapter 77](book/77-bootstrap.md).

## Run the worked versions

The first four commands try the reader, the calculator and the two
rules for function calls from Part I. The last runs the reference
checks. Run each from the directory containing `run.lisp`.

```sh
sbcl --script run.lisp read "(a b . c)"
sbcl --script run.lisp calc "(if nil missing (+ 19 23))"
sbcl --script run.lisp one < examples/scope.lisp
sbcl --script run.lisp two < examples/tower.lisp
sbcl --script tests/check.lisp
```

For the complete check, run `make test`. Run `make book` to create
`build/building-lisps.html` with the sources and interactive recordings.
The book builder also needs Python 3 and `markdown-it-py`. The foreign call in Chapter 73 uses the
system C library and a 32-bit C `int`.

For a **host** REPL, start `sbcl --load load.lisp` and evaluate `(in-package :building-lisps)`.
Try `(lisp-2 (read-one "(funcall #'+ 19 23)"))`. Use `read-one` consistently.
A name you type at the host REPL may belong to a different package.

## Try the Common Lisp subset

```sh
sbcl --script run.lisp cl "(defun twice (n) (+ n n)) (twice 21)"
sbcl --script run.lisp cl < examples/tower.lisp
sbcl --script run.lisp cl < target/simplify.lisp
sbcl --script run.lisp repl target/simplify.lisp
```

The last command starts a **guest** REPL with the simplifier loaded.
Try `(simplify '(+ 0 (* 1 x)) 2)` and then repeat with a budget of 1.
The first call returns `X` and `2`. The second returns `NIL` and `EXHAUSTED`.
Use Ctrl-D to leave. Omit the file name to start with just the guest library.

## Work on your own implementation

Start `sbcl --load workbench.lisp` and enter `(in-package :building-lisps)`.
The [workbench](workbench.lisp) creates `work/my.lisp` for your definitions.
Edit that file, call `(reload)`, then try the appropriate practice command.
You can do each stage independently. The evaluators in Parts I, VII and VIII
receive a form from the reference reader. For Parts II–VI and IX–XIII write a function
that accepts the entire source string and starts a fresh session.

| Your function | Try it at the REPL |
| --- | --- |
| `(my-read source)` | `(practice :read)` |
| `(my-calc form)` | `(practice :calc)` |
| `(my-one form)` | `(practice :one)` |
| `(my-two form)` | `(practice :two)` |
| `(my-cl source)` | `(practice :cl 6)` for Chapter 6 or `(practice :cl)` for every `cl` example, including Chapter 34 |
| `(my-vm source)` | `(practice :vm 14)` for Chapter 14 or `(practice :vm)` for all of Part IV |
| `(my-heap source)` | `(practice :heap)` for Part V |
| `(my-opt source)` | `(practice :opt)` for Part VI |
| `(my-cps form)` | `(practice :cps 35)` or `(practice :cps)` including `call/cc` |
| `(my-cek form)` | `(practice :cek)` including the wind examples or `(practice :wind)` for those alone |
| `(my-effects form)` | `(practice :effects)` for delimited control and handlers |
| `(my-tasks form)` | `(practice :tasks 45)` or `(practice :tasks)` including the effects examples |
| `(my-conditions source)` | `(practice :conditions 48)` or `(practice :conditions)` for Part IX |
| `(my-clos source)` | `(practice :clos)` for Part X or `(practice :mop)` for the inspection and cache extensions |
| `(my-syntax source)` | `(practice :syntax)` for Chapters 63–64, returning the value of the expanded form |
| `(my-macros source)` | `(practice :macros)` for the shared interpreter and VM examples |
| `(my-unit source)` | `(practice :unit)` for separate compilation and loading |
| `(my-live source)` | `(practice :live)` for the direct session in Chapters 68–70 |
| `(my-heap source)` | `(practice :bounded)` for the ring constructor |
| `(my-image source)` | `(practice :image)` with a freshly restored ring per example |
| `(my-foreign source)` | `(practice :foreign)` for the bounded VM with the foreign primitive |
| `(my-guest-read source)` | `(practice :guest-read)` returning the list of forms |
| `(my-guest-eval source)` | `(practice :guest-eval)` returning the last result |
| `(my-guest-expand source)` | `(practice :guest-expand)` returning the prepared forms |
| `(my-boot source)` | `(practice :boot)` for the compiler examples |

To replace just the collector, try `(practice-collector :sweep #'my-sweep 24)`
or `(practice-collector :copy #'my-copy 25)`. Omit the chapter number to
run all of Part V with the reference compiler and machine. To replace the
optimization passes, try `(practice-conversion #'my-convert)` as described
in [Chapter 33](book/33-relay.md).

A comment like `; one => 42` is an executable expectation. The practice
commands run every marked example for that stage, including the later labs.
Your scratch file stays out of Git. To test the reference implementation,
run `make test`. It checks those comments, runs the [original suite](tests/check.lisp),
[session tests](tests/session-tests.lisp), [machine tests](tests/machine-tests.lisp), [heap tests](tests/heap-tests.lisp),
[optimization tests](tests/conversion-tests.lisp), [control tests](tests/control-tests.lisp),
[effects tests](tests/effect-tests.lisp), [condition tests](tests/condition-tests.lisp),
[object tests](tests/object-tests.lisp), [macro tests](tests/macro-tests.lisp)
and [live system tests](tests/live-tests.lisp). It compares the original
simplifier with SBCL, restores an image in a separate process and runs the
[rebuild suite](tests/bootstrap-tests.lisp).

## What we borrow from the host

The [implementation notes](PLAN.md) document the current ANSI Common Lisp
subset and the differences between the implementations. The interpreter borrows allocation,
garbage collection, multiple-value returns, control transfers and a small
set of primitive functions from the host. The VM manages its own frames,
returns, multiple values and nonlocal transfers. Part V gives the VM a bounded heap for
pairs, frames and closures. The host provides the backing storage,
symbols, bytecode, control records and primitive operations.
In Parts VII and VIII the host allocates and collects the Lisp-1 environments,
requests and continuation records. Each evaluator controls the guest's
order of evaluation and where answers are delivered.

The guest never calls host `eval`. The comparison tests use it on trusted,
repository-owned forms, including examples marked `; cl =>`, `; vm =>`, `; heap =>`, `; opt =>`, `; conditions =>`, `; clos =>` or `; macros =>`. Keep
untrusted inputs out of the test suite.

The examples are for local experiments. The reader interns symbols and the
guest heap budget leaves host memory, recursion and run time unbounded. Treat this as
a programming environment for your own code.
