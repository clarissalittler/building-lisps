# Roadmap · Building a Lisp in our Lisp

The final experiment is to write a Lisp implementation in the Common Lisp
subset we've built. Feed it source, have it read, expand and
compile that source, and run the result on the bounded bytecode machine.
Then retire the original reader and compiler and do it again.

## What we can run

| Part | Chapters | Experiment |
| --- | --- | --- |
| I · Names | 1–5 | Run a [Lisp in a Lisp](book/05-tower.md), then change how a name is resolved. |
| II · Extensibility | 6–9 | Write a [library of guest macros](book/09-library.md). |
| III · State and control | 10–13 | Spend a dynamic budget in the [symbolic simplifier](book/13-simplifier.md). |
| IV · Bytecode | 14–20 | [Compare](book/20-comparison.md) the interpreter, machine and host on the same source. |
| V · Storage | 21–27 | Run [1,300 allocations in 30 slots](book/27-pressure.md) with two collectors. |
| VI · Optimization | 28–33 | Share a mutable box and run [100,001 tail transfers](book/33-relay.md). |
| VII · Continuations | 34–40 | Derive a machine from an evaluator and [search by backtracking](book/40-search.md). |
| VIII · Effects and concurrency | 41–47 | [Capture part of a continuation](book/41-reset.md), handle a choice, suspend a producer and schedule communicating tasks. |
| IX · Conditions and recovery | 48–53 | [Inspect the suspended simplifier](book/53-debugger.md), add budget, keep a partial result or abandon the walk. |
| X · Objects and generic functions | 54–61 | [Install a folding method](book/60-cache.md) and [inspect dispatch](book/61-metaobjects.md) from guest code. |
| XI · The design space of macros | 62–67 | [Vary the bindings](book/62-capture.md), expand an assignment and [compile a file](book/67-phases.md) that defines its own syntax. |
| XII · A living system | 68–73 | Change a [running definition](book/70-redefinition.md) and [inspect a restored cycle](book/72-inspector.md) in a fresh process. |
| XIII · The second build | 74–77 | Have the [guest compiler](book/76-guest-compiler.md) compile itself and [repeat the build](book/77-bootstrap.md) under both collectors. |

Parts VII and VIII take a branch from the small Lisp-1 of Chapter 3.
Part IX returns to the Common Lisp implementation. The [implementation
notes](PLAN.md) distinguish the operators and limits of the two branches.

### Part IX checkpoint

Run the [three programmed policies](examples/recovery.lisp) and try
the same choices at the [debugger prompt](book/53-debugger.md).
The visit log in [the revised simplifier](target/recover.lisp) shows
that none of these choices repeats a subtree. [Chapter 51](book/51-restarts.md)
compares restart lifetime with the reusable segments from Part VIII.
The new operators run in the direct Common Lisp interpreter.

### Part X checkpoint

The [simplifier](target/strategies.lisp) dispatches on two arguments.
The [recording](tools/dispatch-trace.lisp) follows one saved generic
function through a method addition and removal. The old and new method
orders, answers and cache counts are checked in the [tests](tests/object-tests.lisp).
The direct interpreter now uses the same object representation for
conditions and ordinary instances.

### Part XI checkpoint

Compare the binding choices made by [syntactic closures](examples/sealed.lisp)
and [syntax rules](examples/hygiene.lisp). The [custom place](examples/place.lisp)
and [swap](examples/swap.lisp) expose the order and number of evaluations.
The [tests](tests/macro-tests.lisp) run those programs on the interpreter,
the VM, a separately loaded compilation unit and SBCL. The [phase example](examples/phase-demo.lisp)
uses a reader hook and a helper absent from the loading session.

### Part XII checkpoint

[Load two files](book/69-loading.md) in the same session. The old rate
function returns 2 while a new call by name returns 6. Now cross a process
boundary. [Save the ring](book/71-images.md) and find the frame shared
by the two closures before and after changing its slot. Which pieces
of the [suspended search](book/40-search.md) could this image preserve?

### Part XIII checkpoint

The [guest reader](bootstrap/read-guest.lisp) consumes character codes.
The [evaluator](bootstrap/eval-guest.lisp) expands the original
[library](lib/base.lisp) and runs a [version of the simplifier](bootstrap/rewrite.lisp)
with an explicit budget. The [compiler](bootstrap/compile-guest.lisp)
produces instruction listings for all three implementation files.

Run `sbcl --script tests/bootstrap-tests.lisp`. Both generations run
the same suite. The test checks structural equality of the rebuilt
listings within and across collector policies. [Chapter 77](book/77-bootstrap.md)
accounts for the services still supplied by the host.

## A companion volume

Native compilation has its own sequence of experiments. Start with
A-normal form and control-flow graphs, then SSA, dataflow analysis,
register allocation and calling conventions. Choose a target such as
x86-64 or an LLVM backend. Connect stack maps to precise collection,
then ask what incremental compilation and redefinition require of
running native code. The bytecode machine gives us a reference at
each step.

[Back to the book](README.md)
