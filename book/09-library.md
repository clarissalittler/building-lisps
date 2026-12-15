# 9. How little needs to be primitive?

I'd like `(when ready (start) (log-start))` to do both things
in order if we're ready, and neither if we aren't. We already
have `if` to make the decision and `progn` to run the two forms.
Who ought to put them together?

Let's see how much of the language disappears if we leave
one file on disk. At the host prompt, make a guest session
without its usual library.

```lisp
(defparameter *bare* (new-session :library nil))
(run-source "(when t 42)" *bare*)
```

The second line should give you an unbound name. Return to the REPL
and try the following in that same session.

```lisp
(run-source "(defmacro when (p &body forms)
               (list 'if p (cons 'progn forms)))" *bare*)
(run-source "(when t 42)" *bare*)
```

This time you get 42. What did we change in the evaluator? Nothing.
In fact, you can put that definition in a file and give the file to
the guest. That's how [base.lisp](../lib/base.lisp) gets into a new
session. Look for the call to `run-file` in [session.lisp](../src/session.lisp).
Pass the existing session to it. Otherwise the default argument to
`run-file` requests a fresh session, which loads the library, which
requests a fresh session. This is a particularly undignified way for
a Lisp to run out of stack.

## Write a small library from scratch

Start your own `work/base.lisp`. Put `second` and `third` in it.
We could have added these to the primitive table. But if we can write
them in the guest, we get two free tests of `defun` and function calls.
`eql` stays in the primitive table. It makes a promise about objects
including numbers that we don't want to build on the identity of
host integer objects.

```lisp
(list (second '(a b c)) (third '(a b c)) (third '(a)))
; cl => (B C NIL)
```

Add `when` and `unless`. One body argument is a misleadingly easy test.
Try no body, two forms, and a body that had better not run.

```lisp
(let ((n 1))
  (list (when t) (unless nil (setq n 8) (+ n 1))
        (unless t (car 17)) n))
; cl => (NIL 9 NIL 8)
```

To test your own library from the host use
`(run-file "work/base.lisp" *bare*)`. You can call it again after
editing. For comparison the marked examples here run in a session
that already contains the worked library.

Notice the rather odd division of labor in our little library.
We needed a different evaluator rule to get `if`. To get
`when` we wrote a function that arranges for somebody else
to use that rule. Once `when` has expanded there may be no
trace of it in the expression the evaluator runs.

Now suppose we want `(and p q r)`. We could use the same trick
if we knew there would always be three operands. There may be
three hundred. The useful question is how to get rid of *one*
of them and leave a smaller version of the same problem.

## How many rules does and need?

Before looking at the source, supply the missing three right sides.

```text
(and)                  →
(and a)                →
(and a b ... z)        →
```

An empty conjunction is true. A single form can be returned unchanged.
For two or more, produce `(if a (and b ... z) nil)`. We've removed one
argument, so repeated expansion has somewhere to stop. Test the
non-Boolean results too.

```lisp
(list (and) (and 0 'yes) (and nil (car 17)) (and 3 4 5))
; cl => (T YES NIL 5)
```

What happens if we use the recursive rule even on a single operand?
`(and 5)` becomes `(if 5 (and) nil)`. The answer is now `T`.
A test suite made entirely of true and false would be delighted.

Try expanding `(and p q r)` only as far as
`(if p (and q r) nil)`. If `p` fails, we have the answer.
If it succeeds, its value is of no further interest. The
last operand is special precisely because there's nobody
left to take over from it. Now imagine trying to discard the
first successful result in an `or`. What would we return?

## The asymmetry in or

Try the obvious dual rule `(if a a (or b ... z))`. Put it in a
macro named `bad-or`. Arrange for `a` to change every time you evaluate
it. Here is a complete counterexample.

```lisp
(defmacro bad-or (x y) `(if ,x ,x ,y))
(let ((n 0))
  (list (bad-or (setq n (+ n 1)) 99) n))
; cl => (2 2)
```

The first successful result is already in hand when we take the true
branch. We need to hang on to it. Use the fresh temporary from
Chapter 8 and replace the fallback with a recursive call to `or`.
For zero arguments return `nil`. For one return that form unchanged.

```lisp
(let ((n 0) (tmp 42))
  (list (or (setq n (+ n 1)) 99) n (or nil tmp) (or)))
; cl => (1 1 42 NIL)
```

Expand `(or x y z)` **once**. The replacement will still contain
`(or y z)`. Predict whether our interpreter will ever expand that
second call when `x` is true.

## Lab · The clause with nothing in it

Write `cond` using the operators you now have. A clause has a test
followed by any number of forms. The empty sequence of clauses gives
`nil`. For a clause with a body, generate an `if` with a `progn` for
the true branch and a recursive `cond` for the false branch.

```lisp
(let ((n 0))
  (list (cond (nil 8) ((setq n (+ n 1))) (t 9)) n))
; cl => (1 1)
```

The successful clause has a test and **zero** body forms. Generating
`(progn)` here would return `nil`. Repeating the test would increment
the counter twice. We've just written something that returns the
first true primary value and evaluates the test once. Use it.

The last branch in [the solution](../lib/base.lisp) generates
`(or test (cond ...))`. Even for the last clause it keeps that
second operand. In Chapter 11 try removing it when the test produces
two values. The difference is specified in the entries for
[cond](https://www.lispworks.com/documentation/HyperSpec/Body/m_cond.htm),
[or](https://www.lispworks.com/documentation/HyperSpec/Body/m_or.htm)
and [and](https://www.lispworks.com/documentation/HyperSpec/Body/m_and.htm).

Keep a copy of the library. The bytecode machine will have to
[load it from source](18-expansion.md). Eventually we'll give exactly
the same file to a [reader written in the guest](74-guest-reader.md).
What does that reader have to know about `cond`?

[Next · Who set the budget?](10-dynamic.md)
