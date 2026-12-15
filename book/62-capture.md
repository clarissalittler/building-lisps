# 62. Whose name is it?

When we left the macro writer in Chapter 8, a fresh name
seemed to be a pretty satisfactory cure for accidental capture.
It did keep our temporary variable out of the caller's way.
What keeps the caller's local functions out of *our* way?

Let's give the scorekeeper a bonus. The player has 2 points.
The macro supplies 39 more and a helper called `credit` adds
one. That's 42, provided we can agree on whose `credit` to
call and where we left the 2.

Start at the bottom of the example. The caller happens to
keep the score in a variable named `tmp` and has a private
version of `credit` that's considerably more generous than
ours. We'll try three ways of writing the same macro. Follow
one name at a time through the three expansions.

```lisp
; macro lab
(defun credit (x) (+ x 1))
(defmacro raw (x)
  `(let ((tmp 39)) (credit (+ tmp ,x))))
(defmacro fresh (x)
  (let ((n (gensym)))
    `(let ((,n 39)) (credit (+ ,n ,x)))))
(defmacro global-credit (x)
  (let ((n (gensym)))
    `(let ((,n 39)) (funcall 'credit (+ ,n ,x)))))
(flet ((credit (x) (+ x 100)))
  (let ((tmp 2))
    (list (raw tmp) (fresh tmp) (global-credit tmp))))
; macros => (178 141 42)
```

Run `sbcl --script run.lisp cl < examples/capture.lisp`.
The three macros have exactly the same caller. Try to
account for every addition before reading on.

Before doing the arithmetic, take the macro call apart as
we did in Chapter 8. The expander receives one symbol, `TMP`.
It hasn't been given 2. If the caller had written `(car xs)`
instead, the expander would have received a pair, and would
have been under no obligation to know what an `xs` was.

Now comes the uncomfortable bit. The expander has some
symbols of its own to contribute. It wants a name for a
temporary and a name for a helper function. Once we put
all those symbols in the same list, can the evaluator
tell which author put which one there? Look closely at
the last two operands in the expansion.

## Two arrows pointing in opposite directions

Start with `(macroexpand-1 '(raw tmp))`. The expander
returns a form and a true flag. Here is the form.

```lisp
(let ((tmp 39)) (credit (+ tmp tmp)))
```

The last `tmp` came from the caller. The new `let` has
captured it. We add 39 to 39 and then add 100. In `fresh`
we've done what Chapter 8 suggested. Give the new variable
a name the caller couldn't possibly have typed.

```lisp
(let ((#:g1 39)) (credit (+ #:g1 tmp)))
```

The two printed occurrences of `#:g1` stand for *the same*
uninterned symbol in memory. This is a diagram of an
expansion. Reading that text afresh in Common Lisp would
give us two distinct symbols.

This time we add 39 to 2. Where did the extra 100 come from?
The reference to `credit` came from the macro. The caller's
`flet` has captured **it**. In the first accident the macro
captured the caller's name. In the second the caller captured
the macro's name. A fresh temporary addresses the first
accident beautifully.

The third macro calls a function by its symbol. In this
Lisp-2 that asks for the current global definition. It
works because the function I wanted happens to be global.
What if the helper I wanted were a local function where I
defined the macro? What happens if somebody redefines the
global function tomorrow?

## A test that passes by accident

In the replay above select 39 for the caller's `tmp`
and 1 for the addition made by its `credit`. Every row
now reads 79. Before changing anything else predict which
rows will move if you change just the caller's `tmp`.
Restore 39 and change just the local function.

On paper, edit [the three Common Lisp macros](../examples/capture.lisp)
and run them again. The [recording program](../tools/macro-trace.lisp)
makes the same two edits in [a procedural transformer](../examples/sealed.lisp)
and [a pattern transformer](../examples/hygiene.lisp). We'll
implement those two next.

## What can a macro designer choose?

These decisions can be made separately. As you work through
the examples, try changing one at a time.

| Decision | Two experiments |
| --- | --- |
| What does the transformer receive? | A tree of symbols, or identifiers with binding information |
| How does it compute? | Run a guest procedure, or match a pattern and fill a template |
| Whose environment supplies a name? | Use the caller's, or carry the definition's along |
| What triggers a rewrite? | Calling an operator, or merely mentioning a variable |
| Who may decline? | Expand a required piece of syntax, or offer an optional compiler shortcut |
| What does the consumer need? | An expression to evaluate, or a recipe for both reading and writing |
| When is it needed? | While reading characters, compiling forms, loading code or executing it |

Calling a macro *procedural* tells us very little about
its binding behavior. We'll use an ordinary procedure to
implement a hygienic example in Chapter 63. We'll also see
a case where we might **want** to capture a name.

## Lab · Name the binding on purpose

Before declaring victory over capture, let's write a macro
whose entire reason for existing is to let the caller use
a name the macro supplies. Inside `with-it` I want `it` to
mean the value I just computed. Outside, I'd like my own
`it` back.

```lisp
(defmacro with-it (value &body body)
  `(let ((it ,value)) ,@body))
(let ((it 7))
  (list (with-it 42 it) it))
; macros => (42 7)
```

Replace the binder in the macro with a fresh symbol. Why
does that break this particular interface? Now give the
caller the choice of name with `(with-result answer 42
(+ answer 1))`. Which identifiers in the expansion should
come from the caller?

For these chapters `; macros =>` checks both Common Lisp
paths, a separately compiled unit and SBCL. `; syntax =>`
checks our experimental Lisp-1. `; unit =>` checks the
file compiler and loader.

[Next · Carry an environment with the form](63-closures.md)
