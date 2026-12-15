# The ANSI Common Lisp project

What would count as having implemented a substantial piece of ANSI
Common Lisp? Here is one way to make the question testable. Save the
[complete simplifier](target/simplify.lisp) and run it unchanged, through
the interpreter, the original bytecode machine, the two guest heaps
with and without optimization, and SBCL. The guest implementations evaluate all guest forms
themselves, including macro bodies. Then make it pass the smaller
experiments below. A single large example leaves a lot of room for
agreeing by accident.

## The original acceptance program

The input is a binary tree over `+` and `*` with integer or variable
leaves. Visit the children first. Remove additive and multiplicative
identities and fold pairs of integers. Every successful rewrite spends
one unit of a dynamically bound budget. Return both the new expression
and the number of changes. Abort the whole traversal if we need one
rewrite too many.

```lisp
(multiple-value-list (simplify '(+ (* 1 x) (* 2 3))))
```

Here `(* 1 x)` becomes `x` and `(* 2 3)` becomes `6`. The root stays
as an addition. The result is `((+ X 6) 2)`. Give the same call a
budget of 1 and the result should be `(NIL EXHAUSTED)`. A budget of 0
should still let an unchanged variable through. Try that last case
before reading `spend-rewrite`.

Run `sbcl --script tests/target.lisp` to check the file and seven further
calls in all seven configurations. For the separate self-compilation test
run `sbcl --script tests/bootstrap-tests.lisp`. The [roadmap](ROADMAP.md)
covers all 77 chapters. Each table below describes a particular implementation.
Later branches can deliberately leave out earlier features.

## The shared Common Lisp subset through Part VI

| Area | Implemented | Left out |
| --- | --- | --- |
| Input | Interned names, signed decimal integers, quote, function quote, proper and dotted lists, line comments and one level of backquote | Nested templates, strings, package syntax, reader extensions and general numeric syntax |
| Functions | Symbol names, lexical closures, `flet`, `labels`, `defun`, required, optional, supplied-p and rest parameters | Destructuring, `&key`, `&aux`, documentation strings and compound function names |
| Macros | Flat global `defmacro` forms, `&body`, fresh symbols and one-step global expansion | Local macros, symbol macros, environment objects and general compilation environments |
| State | Lexical assignment, `let`, `let*`, global special variables and leading `special` declarations in binding bodies | Generalized assignment, other declarations and a separate compilation environment |
| Results and control | Multiple values, named exits, dynamic tags and cleanup | `tagbody`, `go`, conditions and restarts |

The [primitive list](src/core.lisp), [session additions](src/session.lisp)
and [guest library](lib/base.lisp) define the available functions. Some CL
macros, including `defun` and `multiple-value-bind`, are dispatcher cases in
this implementation. Only guest-defined macros are visible to
`macroexpand-1`. The interpreter expands a call when it reaches it. The
compiler expands the call while compiling the enclosing form.
Implementation errors use host conditions and some malformed forms are diagnosed only
when called. The experiments below specify the behaviors we're testing.
Passing them makes no claim of full ANSI conformance.

## Part II · Programs that extend the language

| Chapter | Construction | Test that distinguishes two implementations |
| --- | --- | --- |
| 6. Reading a file | Separate the cursor from `read-one`, add a persistent global environment, a read–eval–print loop and `defun` | A form calls a function defined by the preceding form. A fresh session can't see that definition. |
| 7. Calling conventions | Required, `&optional`, supplied-p and `&rest` parameters, `apply`, full pair sequencing in `setq`, simple `let*` | Pass `nil` explicitly, then omit the argument. A default form with a side effect runs exactly once across the two calls. |
| 8. Code that builds code | Backquote, comma, splicing, `defmacro`, `&body`, `macroexpand-1` and fresh symbols | Expand a macro without running its argument. Run the expansion with a caller variable that has the same printed name as the temporary. |
| 9. A library in the guest | Define `when`, `unless`, `and`, `or` and `cond`, then add `eql`, `second` and `third` | Count evaluations of a successful non-final `or` operand. Use a value other than `t`. |

The standard's [ordinary lambda lists](https://www.lispworks.com/documentation/HyperSpec/Body/03_da.htm)
and [`defmacro`](https://www.lispworks.com/documentation/HyperSpec/Body/m_defmac.htm)
describe a larger language. Our binder handles the flat
parameter lists used in this book.

## Part III · State, values and control

| Chapter | Construction | Test |
| --- | --- | --- |
| 10. Dynamic extent | `defvar`, `defparameter` and simple `special` declarations with a dynamic binding stack | Call a function defined outside a rebinding, then call it after leaving the rebinding. |
| 11. More than one answer | `values`, `multiple-value-bind` and `multiple-value-list`, with explicit single-value contexts | Distinguish zero values from one `nil`. Forward all values through the chosen branch of `if`. |
| 12. Leaving early | `catch`, `throw`, `block`, `return-from` and `unwind-protect`, including implicit function blocks | Cross two cleanup forms and a dynamic binding. Verify cleanup order, restoration and both returned values. |
| 13. The simplifier | Run the entire file and compare it with the host reference in a fresh session | Check successful and exhausted traversals, nested budgets, a zero-change traversal and a second call after an escape. |

Read [`defvar`](https://www.lispworks.com/documentation/HyperSpec/Body/m_defpar.htm),
[`values`](https://www.lispworks.com/documentation/HyperSpec/Body/f_values.htm),
[`catch`](https://www.lispworks.com/documentation/HyperSpec/Body/s_catch.htm),
[`throw`](https://www.lispworks.com/documentation/HyperSpec/Body/s_throw.htm)
and [`unwind-protect`](https://www.lispworks.com/documentation/HyperSpec/Body/s_unwind.htm)
with an eye on which environment each operation consults and which
values it has to preserve.

## Part IV · A second implementation

The [compiler](src/compiler.lisp) emits [three-byte instructions](src/bytecode.lisp)
and an in-memory pool of Lisp objects per chunk. [The VM](src/machine.lisp)
runs a loop over these bytes, with a stack of pending operands and a separate
control stack. Each activation allocates a vector of slots. A closure saves the
chain of enclosing vectors. The machine represents pending transfers explicitly
so it can abandon a call, restore dynamic bindings and run cleanup instructions.

| Probe | What to look for |
| --- | --- |
| `sbcl --script run.lisp dis '(if nil (car 17) 42)'` | Absolute branch destinations, in bytes |
| `sbcl --script run.lisp trace '((lambda (x) x) 42)'` | A suspended caller and the return to its next instruction |
| `sbcl --script run.lisp vm < examples/counter.lisp` | Two closures sharing a slot and a second independent activation |
| `sbcl --script tools/count.lisp examples/tower.lisp target/simplify.lisp` | Executed instructions and peak control records, excluding startup and compilation |

Keep macro definitions and global special proclamations in earlier top-level
forms. Both engines support that convention. A compiled call retains its
expansion across macro redefinition. Function names still use the current global
table. Recompile earlier code if you change a macro or proclaim a variable special.
The compiler may diagnose invalid code even in a branch that never executes.

The VM runs guest calls without host recursion. Parsing, compiling deeply
nested syntax and recursively expanding macros still use host resources.
Bytecode is internal to this process. A field can address a pool entry or a
jump target up to 65,535. The emitter rejects larger fields. There is no
untrusted bytecode loader or persistent image format.

## Part V · Representation and garbage collection

The [heap machine](src/heap-vm.lisp) executes the same bytecode with
tagged integers and references to pairs, frames and closures. A session
owns one [arena](src/heap.lisp) and runs one machine at a time. Collection
happens synchronously at allocation requests. The [collectors](src/collectors.lisp)
share a visitor for machine and session roots, including temporary
operands and pending transfers. Both trace iteratively.

| Experiment | Expected observation |
| --- | --- |
| [Counter](book/22-counter.md) with both functions, just the first, or neither | Five, three or zero survivors |
| [Cycles and long lists](tests/heap-tests.lisp) | Shared references survive relocation. An unreachable cycle disappears. A 20,000-pair spine needs no recursive marker. |
| [Pressure](book/27-pressure.md) | At 30 positions we finish 1,300 allocations. At 29 a three-pair request fails with 27 objects live. |

Capacity counts variable-sized objects. The copying policy reserves
two regions of that capacity. The heap budget excludes code, symbols,
backing storage, collector metadata and VM control records. SBCL manages
these resources. [Export](src/words.lisp) gives the host a snapshot
of ordinary data and a display name for a closure. The guest session
retains callable definitions. There's no public handle to a moving object.

## Part VI · Optimizing the heap machine

Use `(new-heap-session :mode :tail)` for the complete sequence. Each
mode builds on the previous one. Select the mode when creating the
session so that expansion and execution agree on the closure layout.

| Mode | Change | Check |
| --- | --- | --- |
| `:base` | Original linked frames | The Chapter 27 measurements still hold |
| `:flat` | [Analyze lexical addresses](src/conversion.lisp) and [share boxes](src/flat.lisp) | Keeping one counter retains two objects |
| `:direct` | Skip closure creation for immediately applied lambdas and local functions used only as operators in the creating chunk | Two direct calls in [this example](examples/direct.lisp) |
| `:tail` | Give the callee the existing continuation where the remaining instructions allow it | The [relay](examples/relay.lisp) peaks at two control records |

The conversion boxes every captured location. It handles recursive
local bindings and block tokens. The escape test is conservative
about any use as a value or by another procedure. The tail pass follows
forward jumps, dynamic unbinding and uncaptured block exits. It preserves
catch targets, captured block exits and cleanup work. Eligible tail calls
use bounded control space, including calls through `funcall` and `apply`.
The machine still allocates activations. Retained data and pending
nonlocal control obligations can still grow. These are implementation
choices for this subset.

The [decision tests](tests/conversion-tests.lisp) check the rewritten
instructions and space bounds. The [measurements](tools/probes.lisp)
count guest objects and control records. They exclude host allocation.

Part XII reuses the linked-frame heap for [images](book/71-images.md)
and Part XIII targets it with a [guest compiler](book/76-guest-compiler.md).
Full ANSI conformance and a complete numeric tower remain outside the project.
Native compilation has a separate
[companion plan](ROADMAP.md).

## Part VII · A second route to a machine

The [two transformed walks](src/tree-cps.lisp) use the same binary
expression grammar and rewrite budget as the original simplifier.
They are host programs checked against the guest implementation.
Then both new evaluators implement the Chapter 3 language, using its
reader, primitives and explicit lexical bindings. They work on one
form at a time. Each call yields one value.

| Operation | Representation | Boundary |
| --- | --- | --- |
| [CPS](src/cps.lisp) | Host callback for each continuation, tagged requests in a loop | The host collector manages requests and closures |
| [CEK](src/cek.lisp) | Explicit control, environment and persistent continuation records | Mutable registers represent one running computation |
| `call/cc` | Reusable continuation of the current guest evaluation | One argument, usable only with its original evaluator. Mutable bindings remain shared |
| [Dynamic extent](src/winders.lisp) | Shared wind paths and explicit exit and entry frames | CEK only. Covers guest returns and continuation jumps. Host errors abort the run |

The new control operators are Scheme-inspired extensions to the Lisp-1.
The Lisp-2 implementations keep their existing Common Lisp control
operations. Part VII omits multiple values, delimited control,
transfers into or out of wind hooks as a supported interface, and
persistent serialization of a continuation. The [tests](tests/control-tests.lisp)
exercise deep terms built in memory. Reading deeply nested concrete
syntax still uses the host stack.

## Part VIII · Effects and concurrency

`effects` extends the CEK environment. `tasks` also loads a
[guest library](src/task-library.lisp). Both retain the single-value,
single-form interface and the restrictions on wind hooks from Part VII.

| Feature | Representation | Boundary |
| --- | --- | --- |
| [Delimited control](src/effects.lisp) | Copy frames through the nearest matching prompt and compose with the caller on resumption | `shift` requires `reset`. Captured cells stay shared. |
| `handle` and `perform` | One named operation per prompt with an optional normal-return procedure | One payload and one resumption argument. Clauses run outside their own handler. |
| [Coroutines](lib/coroutines.lisp) | A closure holds the next step | One input per call. The wrapper consumes each suspension once. |
| [Scheduler](lib/scheduling.lisp) | A ready queue of thunks and two [queues](lib/queues.lisp) per channel | Cooperative, single threaded, synchronous communication within one run. A blocked report ends the run. |

The guest controls dispatch. The host can [record](tools/task-trace.lisp)
queue snapshots. The history grows with the number of turns even when
continuation depth stays bounded. The [tests](tests/effect-tests.lisp)
check both properties. There is no preemption or external event loop.

## Part IX · Conditions and restarts in the interpreter

The `cl`, `repl` and `debug` commands extend the shared subset.
The VM and both heap machines still implement the earlier language.
The interpreter enables simple keyword tokens in [read-next](src/reader.lisp)
and keeps a class table per session. Part X generalizes the initial condition layout and readers.

| Facility | Supported | Outside this experiment |
| --- | --- | --- |
| [Condition objects](src/conditions.lisp) | `condition`, `warning`, `serious-condition`, `error`, `make-condition`, shared readers and `typep` for named classes | Redefinition, general type specifiers and reports |
| Signaling | `signal` and `error` on an instance or class name, `handler-bind`, `handler-case` with `:no-error` | Format strings, automatic conversion of host faults, break settings |
| [Restarts](src/restarts.lisp) | Named `restart-bind` and `restart-case`, `find-restart` by name or object, `restart-name`, `compute-restarts`, `invoke-restart` | Anonymous restarts, condition filters and associations, report, test and interactive options |
| [Debugger](src/debugger.lisp) | Explicit unhandled guest errors, procedure arguments, dynamic bindings and literal restart arguments | Stepping, inspecting arbitrary lexical cells or modifying frames |

Guest handlers and restart entries have explicit dynamic stacks.
The interpreter uses fresh host catch keys for escaping clauses. A guest
handler can't catch a malformed form or a host primitive failure. In
ordinary sessions an unhandled guest error becomes a host diagnostic.
`debug` runs an interactive loop before unwinding. The offline chapter
replays recorded decisions. [Part IX tests](tests/condition-tests.lisp)
compare portable examples with SBCL and test the guest prompt directly.

## Part X · A subset of CLOS in the direct interpreter

The interpreter implements `defclass`, `defgeneric` and `defmethod`.
Part XI's assignment expander handles the two slot places. Host structures store guest data. All
class ordering, specializer matching, method combination and caching
are implemented here. Part XI extends the original VM with macro facilities. CLOS remains interpreter-only.

| Area | Supported | Boundary |
| --- | --- | --- |
| [Classes](src/classes.lisp) | Multiple inheritance, class precedence, effective instance slots, `find-class`, `class-of`, `class-name`, named-class `typep` | Define parents first. No class redefinition, class slots or user metaclasses. Guest integers share one class. |
| [Initialization](src/objects.lisp) | `make-instance`, `initialize-instance` with rest arguments, keyword initargs, captured initforms, readers, writers, accessors, `slot-value`, `slot-boundp`, `slot-makunbound` | Initargs must name slots. Part XI integrates these two slot places into generalized assignment. |
| [Generic functions](src/methods.lisp) | Required parameters with an optional rest list, class and `eql` specializers, argument precedence, addition by `defmethod`, replacement and `remove-method` | No `&optional` or `&key` parameters on generics. Generics with any `eql` specializer bypass class caching. |
| [Combination](src/combination.lisp) | Standard primary, `:around`, `:before`, `:after`, local `next-method-p` and `call-next-method` | No user-defined combinations. Missing methods, changed applicability and invalid class definitions use host diagnostics. |
| [Inspection](book/61-metaobjects.md) | `find-method`, `method-qualifiers` and `compute-applicable-methods` plus four MOP-style queries and `dispatch-counts` | The five extensions are built-ins. The guest inspector assumes class specializers. |

The [tests](tests/object-tests.lisp) check portable chapter programs
against SBCL in fresh host packages. Guest-specific expectations use
`; mop =>`. [Chapter 60](book/60-cache.md) replays changes to one live
generic function from the [dispatch trace](tools/dispatch-trace.lisp).

## Part XI · Expansion and phases

| Path | Included | Limits |
| --- | --- | --- |
| [Lisp-1 syntax](src/syntax.lisp) | `let-syntax`, a three-argument procedural transformer, syntactic closures with exceptions, lexical renaming and [pattern rules](src/rules.lisp) | One form. Proper lists, unique pattern variables, wildcard, literal identifiers and trailing ellipses with one repetition depth. No recursive transformer bindings. |
| [Common Lisp syntax](src/expansion.lisp) | `macrolet`, `symbol-macrolet`, `macroexpand`, `&whole`, `&environment` and `define-compiler-macro` | Flat macro lambda lists. Local macro bodies should use only available syntax, arguments and global helpers. No general lexical environment inspector. Compiler macros apply to direct calls in compiled code. |
| [Places](src/places.lisp) | `setf`, `incf`, `define-setf-expander`, `get-setf-expansion`, variables, pair fields, user expanders and the two Part X slot places | `incf` and the guest `swap` example assume single-store places. Slot access needs the interpreter. No full library of built-in places. |
| [Compilation units](src/phases.lisp) | `compile-unit` collects VM chunks. `load-unit` runs them in another session. Top-level `progn`, explicit `eval-when` situations, compile-time macro definitions and session-local reader hooks | In-memory only. No FASL serialization, general readtable API, or full ANSI top-level and declaration processing. The reader permits terminating hooks on `@`, `~` and `^` and recursive reads of one datum. |

The new Common Lisp operators target `cl` and the original host-allocated
`vm`. The bounded heaps keep the earlier compiled subset. A compiler
macro may return its original call by identity. The interpreter always
uses the ordinary function in that case and for calls the VM optimizes.
The file compiler uses a separate environment for compile-time code.
Only loadable chunks run in the fresh VM. The final result is the
last chunk's values.

[Part XI tests](tests/macro-tests.lisp) compare marked `; macros =>`
programs across the interpreter, VM, file driver and trusted host.
`; syntax =>` and `; unit =>` exercise the guest-specific paths.
Reader hooks and macro bodies run code during reading and compilation.
Use only trusted sources.

## Part XII · A living system

| Path | Included | Limits |
| --- | --- | --- |
| [Direct session](src/live.lisp) | `defpackage`, `in-package`, exported `p:x` and private `p::x` names, default guest symbols and keywords | Named packages use `(:use :cl)` and keyword designators. No shadowing, package deletion, conflict resolution or package-aware printer. Session selection persists between loads. |
| [File loader](tools/live-load.lisp) | Read and execute complete forms in order. Existing procedures can outlive global redefinition. | Buffered input, no rollback, concurrent updates or dependency tracking. The nested redefinition exercise describes the direct guest. |
| [Base heap](src/image.lisp) | `rplaca` and `rplacd`, one special root, reachable pairs, frames and closures, nested bytecode, numbered graph inspection | Trusted input, same instruction set. No live computations, flat closures, saved primitive functions, compound code literals, other globals or open resources. The restore session starts without the library. |
| [Foreign primitive](src/words.lisp) | `foreign-abs` checks a tagged integer for the C library on the SBCL lab platform | One signed 32-bit signature. No raw pointers, user-selected routines, callbacks or ownership transfer. |

The [session tests](tests/live-tests.lisp) exercise partial loads and both
collectors. `make test` also runs [the image driver](tools/image.lisp)
in two processes. The initial heap uses mark and sweep. The restored heap
forces copying at allocation points.

## Part XIII · The rebuilt language

The [driver](src/bootstrap.lisp) seeds the linked-frame machine without
a library. Feed the [base library](lib/base.lisp) explicitly when a
program uses those macros. The guest language below is the common input
of the last evaluator and compiler.

| Area | Supported | Boundary |
| --- | --- | --- |
| [Input](bootstrap/read-guest.lisp) | ASCII spellings, signed decimal integers, whitespace, line comments, proper lists, quote and one level of backquote with comma and splicing | No dotted input, dispatch characters, strings, keywords or packages. The host maps complete names to symbols. |
| [Expressions](bootstrap/eval-guest.lisp) | Integers, `t`, `nil`, lexical variables, `quote`, `if`, `progn`, parallel `let` with explicit initializers, `lambda`, top-level `defun`, named calls, lambda applications, `funcall` | Separate variable and function bindings. One body expression per binding form, fixed positional parameters, one result. Use `progn` for sequencing. No mutation, special bindings, nonlocal control or object protocol. |
| Expansion | Top-level `defmacro` with positional parameters and a final `&rest` or `&body`, ordinary helper functions, recursive expansion outside quotation | The transformer evaluator handles the simple bodies used by the library. No local macros, hygiene, destructuring or general phase control. Source should be well formed. |
| Primitives | `+ - * = < eq eql cons car cdr list append atom null integerp gensym`, plus interning and diagnostics | The evaluator itself also uses the VM's `apply`. The comparison harness expects ordinary data results, with no portable identity test for returned closures or independently generated names. |
| [Code generation](bootstrap/compile-guest.lisp) | Closure listings, lexical addresses, argument checks, absolute branch targets, global definitions and ordinary calls | Host assembler and VM. Three-byte instructions with 16-bit fields. No tail pass or native code. The heap and host memory bound practical program size. |

The [rebuild test](tests/bootstrap-tests.lisp) checks two generations
under both collectors. The [explicit-budget simplifier](bootstrap/rewrite.lisp)
reproduces the original three answer lists. It has no dynamic budget to
restore. The larger interpreter still owns [condition inspection](examples/inspect-budget.lisp)
and passes plain data to the rebuilt language.

[Back to the contents](README.md)
