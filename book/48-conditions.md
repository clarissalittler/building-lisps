# 48. What went wrong?

Suppose you've sent me a bug report. You ran the
[Chapter 13 simplifier](../target/simplify.lisp) with a budget
of one and it gave up. I've still got your input and the answer
you got back. What can I tell from those two pieces of evidence?

```lisp
; preload target/simplify.lisp
(multiple-value-list (simplify '(+ (* 1 x) (* 2 3)) 1))
; conditions => (NIL EXHAUSTED)
```

Which multiplication did we get stuck on? The person who wrote
`walk` can tell us by looking at the code. The person who just
got back `(NIL EXHAUSTED)` has considerably less to go on.

We've also thrown away the work that replaced `(* 1 x)` with
`x`. I'd like to fix both problems. Let's start by keeping the
information available at the instant we run out of rewrites.

We're back in the Common Lisp interpreter from Chapters 6–13.
Use `sbcl --script run.lisp cl` and paste a whole example,
ending with Ctrl-D, or use `sbcl --script run.lisp repl` to
keep definitions between experiments. A `; preload` comment tells
the test runner which file to load first. For the opening example
use `sbcl --script run.lisp repl target/simplify.lisp`. Start
a fresh session before defining a condition class a second time.
We'll leave the bytecode machine where we left it in Part VI.

The last few chapters might suggest a rather ambitious solution.
Capture the rest of the tree walk and hand it to the caller.
The caller could decide whether to resume it. We could certainly
design a language that worked that way. Let's see how much of
the problem we can solve while leaving the walk right where
it is on the stack.

Stop in `combine`. We have the two integers 2 and 3. We know
we'd like to replace the node by 6. We also know we're out of
money. The first two facts are going to be much harder to
reconstruct once we leave `combine`. So we'll make a little
record of them now. Then we'll look for somebody interested
in the record *while we're still here*.

## Make the problem an object

Two people might be interested. Someone keeping a log wants
to hear about any error. Someone willing to pay for one more
rewrite wants to know specifically that the budget ran out.
We'll give our record a type, `budget-empty`, and make that
type a kind of `error`. The last two questions in this
experiment are the ones those two people would ask.

```lisp
(define-condition budget-empty (error)
  ((node :initarg :node :reader stuck-node)
   (proposal :initarg :proposal :reader proposed-value)))

(let ((c (make-condition 'budget-empty
                         :node '(* 2 3) :proposal 6)))
  (list (stuck-node c) (proposed-value c)
        (typep c 'error) (typep c 'condition)))
; conditions => ((* 2 3) 6 T T)
```

Read one slot specification aloud. The slot is named `node`.
The caller supplies its initial value after the keyword `:node`.
The function `stuck-node` retrieves that value. These are three
different names. Change just the name of the slot and run the
program again.

A condition is an ordinary object we can keep in a variable.
So far we haven't interrupted anybody. We could make a hundred
of these in a list and go home for the day.

## Build the representation

For this first implementation use one record for the facts
shared by all instances of the class and one for each
individual problem. Here's enough information for the
example above.

```text
types     (BUDGET-EMPTY ERROR SERIOUS-CONDITION CONDITION)
slots     ((PROPOSAL . :PROPOSAL) (NODE . :NODE))
fields    ((NODE . (* 2 3)) (PROPOSAL . 6))
```

The worked [condition constructor](../src/conditions.lisp)
now shares the [class and instance records](../src/classes.lisp)
from Chapter 54. To build the smaller version first, keep
the class names and slot information in lists as shown here.

For now allow one parent. Build the list of types by
prepending the new name to the parent's list. Share the tail. To answer a
type question, look for the requested name in the list.
`member` returns a tail on success. We choose to turn it into
`t` for our small `typep`.

Install each reader as a function that remembers the class and
the slot name. It needs to check the type of its argument and
find the slot's *association*. Try a present value of `nil`.

```lisp
(define-condition missing-input ()
  ((value :reader given-value :initarg :input)))
(define-condition missing-leaf (missing-input) ())
(let ((c (make-condition 'missing-leaf :input nil)))
  (list (given-value c) (typep c 'missing-input)
        (typep c 'error)))
; conditions => (NIL T NIL)
```

An empty parent list gives us `condition`. The subclass inherits
the reader. Omit `:input nil` entirely and try reading the slot.
What extra information would we need if we stored just a list
of values initialized to `nil`?

## Lab · A keyword we were already using

The [reader](../src/reader.lisp) interns keywords in the host
keyword package when reading source for the interpreter. They
evaluate to themselves. Before adding this feature, search the
evaluator for every keyword used as an internal marker.

```lisp
(let ((x :dynamic) (y :unbound))
  (list x y `(:comma :splice)))
; conditions => (:DYNAMIC :UNBOUND (:COMMA :SPLICE))
```

If a legal value could tell the interpreter to start looking
for a dynamic binding, we'd have a fairly remarkable bug.
Compare [the private markers](../src/state.lisp) with the
two markers used by the template reader in Chapter 8.

The [definition syntax](https://www.lispworks.com/documentation/HyperSpec/Body/m_defi_5.htm)
allows many more choices. For now we require a single keyword
initarg per slot and allow one optional reader. Save the
question of how readers with the same name can serve several
unrelated classes for Part X.

[Next · Who wants to know?](49-signaling.md)
