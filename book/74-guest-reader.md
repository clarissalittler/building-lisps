# 74. Who read the reader?

How much of Lisp did we have to write before we could write
the rest in Lisp? We've now got enough to try the experiment
on the implementation itself. We'll give the guest three
jobs. Read the source files, make sense of the definitions
in them and compile them into instructions our machine can
run. The files we'll eventually give it are the ones in
which we teach it to do those three jobs.

Let's start where we did in Chapter 1. Our first
reader was a Common Lisp program that used `char` to look
at a string. We'd now like the program doing the reading
to be one our own compiler can compile. We could start by
implementing strings, indexing and a library of character
operations. Or we could ask what we actually did with
that string.

We looked at the next character, moved forward by one,
and occasionally remembered where we started a token.
A list will do. Its car is the next character code, its
cdr is the rest of the input, and we can collect the
characters of a token as we go. For once, turning
everything into a list is going to save us some work.

Try the finished guest reader on [the scope experiment](../examples/scope.lisp)
and on [the interpreter from Chapter 5](../examples/tower.lisp).
The first ought to give us back a program we recognize. The
second contains another program inside a quotation. How far
inside that quotation should the reader go?

```sh
sbcl --script tools/bootstrap-run.lisp read examples/scope.lisp
sbcl --script tools/bootstrap-run.lisp read examples/tower.lisp
```

Look at the extra pair of parentheses around each answer. Our
reader returns a list of all the forms it found. It hasn't tried
to evaluate the call to `f`, so it hasn't had to make up its mind
about Lisp-1 and Lisp-2 yet. Find `(F 2)` in the second
answer. The reader went all the way in. The quote will tell
the evaluator where to stop.

## The first input is a list of numbers

Start with the input `(x 12)`. The host hands the new reader
`(40 120 32 49 50 41)`. You can see the entire conversion in
`boot-read` in [bootstrap.lisp](../src/bootstrap.lisp). From this
point until we return the forms, the code doing the work is
[read-guest.lisp](../bootstrap/read-guest.lisp), running on our
bounded machine.

We need two results from reading one datum, and I'd rather not
implement multiple values in the compiler just yet. Return a pair
whose car is the datum and whose cdr is the unread suffix. Trace
`b-items`, starting just after the opening parenthesis.

| Action | Accumulated items, backwards | Unread input |
| --- | --- | --- |
| Enter | `()` | `(120 32 49 50 41)` |
| Scan X | `(X)` | `(32 49 50 41)` |
| Skip and read 12 | `(12 X)` | `(41)` |
| Consume the close and reverse | Return `((X 12))` | `()` |

Pause on that last line. The pair `(cons '(x 12) nil)` prints
exactly like a list containing one form. Add a second form so you
can see the difference between the two contracts.

```lisp
(x 12) nil -17 +8 'foo
; guest-read => ((X 12) NIL -17 8 (QUOTE FOO))
```

Write `b-scan` before `b-datum`. Stop at a delimiter without
consuming it. Accumulate digits by multiplying the number so far
by ten, then adding the difference between the next code and 48.
The token `-` needs a second character before it can possibly be
a signed numeral. The empty input and a datum whose value is
`nil` also need different treatment. Which one has no result pair?

The host service `intern-codes` receives one complete spelling.
It maps codes to characters, folds case and interns the name in
the original guest table. No package directives here. Write an
association-list lookup that returns the **entry** on success.
This is the old distinction between finding a binding to `nil`
and finding nothing.

```lisp
(let ((foo 40))
  (let ((FOO nil) (y foo))
    (list (eq 'Foo 'foo) foo y)))
; guest-eval => (T NIL 40)
```

## Lab · Read a reader

Run the command above on `bootstrap/read-guest.lisp`. Can it
recognize every token used to define itself? Try the same thing
with [the library](../lib/base.lisp). Follow `b-backquote` and
`b-template` on the first macro. The fresh comma and splice
markers disappear before we return the result.

We've dodged a question. A program had to be running to do that
reading. For the moment `boot-seed` loads these files with our
previous reader and compiler. Circle that call. In Chapter 77
we'll arrange for it to be unavailable during the rebuild.

[Next · An evaluator in the guest](75-guest-eval.md) · [Contents](../README.md)
