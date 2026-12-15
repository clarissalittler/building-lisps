# 69. How much of a file ran?

Suppose you fix the last parenthesis of a file after a load failed.
Is it safe to load the file again?

Before we break a file, let's give ourselves a way to see
whether we've run part of it twice. Imagine the first two
lines below at the top of the file. Type them a second time
in the *same* session, just as a second load would.

```lisp
(defvar *loads* 0)
(setq *loads* (+ *loads* 1))
(defvar *loads* 0)
(setq *loads* (+ *loads* 1))
*loads*
; live => 2
```

I like `defvar` for this question. It looks as though the second
copy of the file should reset the counter. It very carefully refrains
from doing so.

There are at least three moments at which a load might
be said to have succeeded. We might have read all the
characters from disk, turned them all into Lisp objects,
or finished evaluating all the forms. A missing parenthesis
can get past the first of these. A call to an undefined
function can get past the second.

Now take a file with a good definition on the first line
and a mistake on the last. By the time we discover the
mistake, have we installed the definition? The answer is
a property of the loop we wrote in Chapter 6. We can
work it out with a file two characters longer than the
definition itself.

## Load the first half of a mistake

Start a **host** REPL with `sbcl --load load.lisp`. Run these forms
individually. The handler lets us stay at the prompt.

```lisp
(in-package :building-lisps)
(defparameter *s* (new-session))
(run-file "examples/original.lisp" *s*)
(handler-case (run-source "(defun rate () 3) (" *s*)
  (incomplete-input () :oops))
(run-source "(rates:bill 7)" *s*)
```

You'll get 14, `:oops` and 21 from the last three forms. Draw a
vertical line after the complete `defun`. Everything to its left
already had an opportunity to change the session when we discovered
the unmatched parenthesis.

Find the loop in [session.lisp](../src/session.lisp). It buffers
the file's characters, then alternates `read-in-session` and
`top-level`. Incremental here describes *when we install effects*.
We still pay for the whole source string. Compare the chunk
collection step in [Chapter 67](67-phases.md).

Try replacing the loop with a call that reads all the forms up front.
The last example would now leave the old rate in place. There's a more
serious problem. Look at [original.lisp](../examples/original.lisp).
How would the reader know what package to use for `rate`? Our loader
even leaves the last package selected for the next file. Each file
in the example explicitly selects its own.

## Share a session across files

Write [live-load.lisp](../tools/live-load.lisp) with one call to
`new-session` *outside* the loop over paths. Report the last values
of each file. Try this with a fresh process.

```sh
sbcl --script tools/live-load.lisp examples/original.lisp examples/revision.lisp
```

The output is 14 followed by `(2 6 42)`. Read
[revision.lisp](../examples/revision.lisp) and circle each call
whose answer you can explain. We have two apparently good answers
to the question “What does `rate` return?”

## Lab · Where would you roll back?

Put the bad parenthesis before the definition. Repeat with an
unbound function call after it. For each failure, list what the
reader changed and what the evaluator changed. Would copying the
list of global bindings undo a mutation through a closure stored
in one of those bindings? Keep that objection handy when we start
saving images.

[Next · Replacing a running function](70-redefinition.md) · [Contents](../README.md)
