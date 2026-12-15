# 6. The second form in the file

Yesterday we managed to write an interpreter. Today I'd like
to double a number. There's one small complication. I want
to define `twice`, go away for a cup of coffee, and decide
which number to double when I get back.

We learned how to return a function from `labels`. But
suppose I just type `(twice 21)` at the next prompt. Where
would the evaluator find the name `twice`? The local function
table we went to so much trouble to build is long gone.

```lisp
(defun twice (x) (+ x x))
(twice 21)
; cl => 42
```

Try giving those two lines to `run.lisp two`. We have two perfectly
good reasons for this program to fail. The first one you'll encounter
is “Extra input.” We have spent five chapters carefully defending
ourselves against the second line of a file.

Start the new interpreter with `sbcl --script run.lisp repl`. Enter
the definition on two lines. Then enter the call. The first result is
`TWICE`, the second is `42`. End the session with Ctrl-D on Unix.
In a fresh session try the call by itself.

For the next eight chapters we'll work on one growing implementation.
The `cl` command runs a complete string or standard input and prints
the last result. In the book each fence marked `cl` starts fresh.
The REPL keeps your definitions between inputs.

There are two quite independent ways to lose the second line.
Our reader can throw it away as extra input. Or we can read
both lines perfectly, run the first one, and start a brand new
Lisp for the second. Let's arrange to catch each mistake separately.
First we'll put an ordinary `nil` in front of a number. That
requires no definitions at all. Once we've got both objects
back we'll try to make something the first form *did* visible
to the second.

## Get back the rest of the file

Make a copy of the reader from Chapter 1. Start the cursor at an
argument `i`, initially zero. Leave the recursive descent alone.
Replace the final check for leftover characters with this code.

```lisp
(skip)
(if (peek)
    (let ((form (datum)))
      (values form i t))
    (values nil i nil))
```

These are host multiple values. The first is our object, the second
is where reading stopped and the third tells us whether we found an
object. In [the shared reader](../src/reader.lisp) the top-level call
is `(datum nil)`. That extra argument keeps track of a piece of syntax
we'll add in Chapter 8. `read-one` still requests strict checking for
the earlier chapters.

Try the following at the **host** REPL after loading `workbench.lisp`
and entering `(in-package :building-lisps)`.

```lisp
(multiple-value-list (read-next "nil 42" 0))
(multiple-value-list (read-next "nil 42" 3))
(multiple-value-list (read-next "nil 42" 6))
```

The triples should be `(NIL 3 T)`, `(42 6 T)` and `(NIL 6 NIL)`.
Use the third value to stop. Now try starting at offset 1. You read the
symbol `IL`. The reader is perfectly happy to take your word for it
that this is where the next object starts.

## A first independent exercise

In `work/my.lisp` write `(my-cl source)`. It takes a whole **string**.
Use the supplied `read-next` and `top-level` while you get the loop
right. For now initialize a session with `(new-session :library nil)`.
The library needs macros, and we'd like to get through lunch first.

1. Make one session. Set the cursor to zero.
2. Read a form. If the presence flag is false, return the last result.
3. Evaluate the form with `(top-level form session)`, retain the result,
   advance the cursor and repeat.

Try `(practice :cl 6)`. You can get away with retaining one result for
now. The [worked loop](../src/session.lisp) saves all of them so it
will still work in Chapter 11. For the rest of the chapter, try replacing
the pieces of `top-level` yourself. The other chapters use the same
workbench command with their own number.

```lisp
(defun at-zero (n)
  (if (= n 0) 'here (at-zero (- n 1))))
nil
(at-zero 4)
; cl => HERE
```

A loop that treats `nil` as end of input will never call `at-zero`.

## The lifetime of a definition

Take a look at the first `let` in [Chapter 4's evaluator](../src/two.lisp).
Every entry to `lisp-2` allocates the global function table. Calling
`lisp-2` once per form would give us several extremely short-lived
Lisps. Move that table out to a `session`. Give the session initially
empty tables for macros and special variables too.

What should we do with the local environment from the last
form? Consider these two lines.

```lisp
(let ((x 40)) (defun plus-x (y) (+ x y)))
(plus-x 2)
; cl => 42
```

The second line should be able to use `plus-x`. It shouldn't
be able to use `x`. Yet `x` is needed to get the answer! If
we keep every binding we make, `x` leaks out. If we throw
everything away, we lose the definition. Chapter 3 already
gave us a way to keep a binding alive without making it
visible to everybody. Let the procedure keep it.

Put local variables, local functions and, later, block names in a
separate `scope`. A new top-level form starts with an empty scope. A closure
saves the scope in which it was made. To resolve a function name, try
the saved local functions and then the session's **current** table.

```lisp
(defun ask () (answer))
(defun answer () 17)
(defun answer () 42)
(ask)
; cl => 42
```

Draw what happens if `ask` instead saves the current head of a global
association list. Every subsequent `push` adds a new head in front of
that pointer. Following the old pointer gets you precisely none of the
new definitions. Saving a pointer to a mutable session, or looking up
the active session as we do, fixes this.

In [the new evaluator](../src/interpreter.lisp), read
`install-definition` alongside `resolve-function`. The former builds
a procedure from **unevaluated** parameters and body forms and returns
the name. The latter consults `*session*`, a host special variable bound
by `top-level`. No guest name is installed as a host function.
The [standard description of defun](https://www.lispworks.com/documentation/HyperSpec/Body/m_defun.htm)
will give us one more obligation in Chapter 12.

Try this variation. Which of the bindings survives the `let`?

```lisp
(let ((n 0))
  (defun click () (setq n (+ n 1))))
(list (click) (click) (click))
; cl => (1 2 3)
```

The function is globally accessible. Its counter remains lexical.
Try evaluating `n` by itself at the next prompt.

## Lab · How many times did I press return?

A file can signal an error at an unmatched open parenthesis. At the
REPL we may simply need the next line. The reader signals
`incomplete-input` when it needs another character at the end of the
buffer. A stray close is a different matter.

Paste this into a fresh guest REPL, one line at a time.

```lisp
(defun count-up (x) (+ x 1))
(let ((n 0)) (defun tick () (setq n (count-up n))))
(tick) (+
  40 (tick))
```

Expect 1 followed by 42. If you see 43, you probably retried the
*entire line* when you got another character. The first call to `tick`
was already finished. Keep only the unconsumed suffix when you ask
for more input. Now try `(missing) (tick)`. An evaluator error should
leave the session intact and let the next complete form run.

The file runner reads a file into memory and advances one cursor. The
REPL re-reads only the unfinished form. Both share the same reader
and evaluator. Compare their two loops in [session.lisp](../src/session.lisp).
Put a successful definition just before a syntax error. Does the definition
survive? [Chapter 69](69-loading.md) uses this same test with two files
and a package change.

[Next · Did you mean nil?](07-arguments.md)
