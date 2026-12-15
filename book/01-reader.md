# 1. The pair hiding in the punctuation

Run these before opening the source.

```sh
sbcl --script run.lisp read "(a b c)"
sbcl --script run.lisp read "(a . (b . (c . ())))"
sbcl --script run.lisp read "(a b . c)"
```

Two print the same thing. Somewhere between the shell and the printer we
have lost a considerable amount of punctuation. Where did it go?

Draw a cons as two boxes. The left box holds the `car` and the right box
holds the `cdr`. An arrow means that the box contains a reference.

```text
(a b c)       [ A | • ]──▶[ B | • ]──▶[ C | NIL ]

(a b . c)     [ A | • ]──▶[ B | C ]
```

Try to draw a third picture for the second input. You should run out of
reasons to do so fairly quickly. A dot says “the next datum goes in this
cdr.” An ordinary closing parenthesis supplies `nil` there. The printer
can walk the resulting spine of conses, but it can't tell you which
spelling you used.

**The first job is to turn characters into objects.** We'll borrow conses,
integers and symbols from the Common Lisp running on your machine, which
we'll call the *host*. The language we're building is the *guest*. Sharing
the representation lets us examine a half-finished guest with familiar
host tools. We'll write the code that decides which object each piece of
source denotes.

We'll make this bargain again in [Chapter 74](74-guest-reader.md).
There the reader itself will be a guest program. One test for today is
whether you can say which decisions are still ours if the host supplies
a symbol for each spelling.

## Build a reader in three passes

Start `sbcl --load workbench.lisp`. Enter `(in-package :building-lisps)`.
The workbench loads the solutions and creates `work/my.lisp` if needed. Put
your definitions after its package declaration and call `(reload)` in the
REPL. Redefinition warnings are fine. You can start a fresh SBCL with
`--load load.lisp` any time to get the original definitions back.

For this chapter call your entry point `my-read`. Compare your answers with
`read-one` using `equal`. Don't use the host's `read` or `read-from-string`
in your implementation. They already know the solution to this problem
and several hundred other problems we haven't asked them to solve.

### Pass 1 · A cursor and an atom

Copy the following into your file. The local functions share one variable,
`i`. A successful `datum` must consume exactly one object, leaving `i`
at the first character after it. Try to keep that promise as you extend it.

```lisp
(defun my-read (source)
  (let ((i 0))
    (labels ((peek ()
               (when (< i (length source)) (char source i)))
             (take ()
               (prog1 (peek) (incf i)))
             (skip ()
               (loop while (whitespace-p (peek)) do (take)))
             (token ()
               (let ((start i))
                 (loop until (delimiter-p (peek)) do (take))
                 (subseq source start i)))
             (datum ()
               (skip)
               (when (delimiter-p (peek)) (error "Expected atom at ~D" i))
               (atom-from-token (token))))
      (let ((answer (datum)))
        (skip)
        (when (peek) (error "Extra input at ~D" i))
        answer))))
```

The three helpers `whitespace-p`, `delimiter-p` and `atom-from-token`
are supplied in [reader.lisp](../src/reader.lisp). Try `(my-read " -17 ")`,
`(my-read "-")` and `(my-read "a b")`. The last should fail at offset 2.
If SBCL enters the debugger, select the restart that returns to the top
level, usually `abort`.

Now replace `atom-from-token`. Skip an initial sign for the digit test.
Insist on **at least one** remaining digit before using `parse-integer`.
Why? `(every #'digit-char-p "")` returns true. Without the length check,
you've made subtraction a rather difficult operation to spell.

For a name, uppercase the token and call
`(intern name :building-lisps.names)`. That package inherits the host's
standard CL symbols. A fresh name like `WOMBAT` lives in the guest names
package. `QUOTE` resolves to the very symbol used in our evaluator's
`case` clauses. Interning gives repeated names a stable identity.

```lisp
(eq (my-read "wombat") (my-read "WOMBAT"))
```

That host experiment should give `T`. No value has been assigned to
`WOMBAT`. In fact, we haven't implemented assignment.

Our grammar is deliberately small. Names start with a letter or one of
`+-*/<>=!?_` and may also contain digits thereafter. Signed decimal
integers take precedence. Leave out floats, strings, escapes and package
prefixes. Fail on unsupported punctuation so a typo has a fighting chance
of being noticed.

### Pass 2 · Parentheses

Replace the last two lines of the local `datum` definition after `(skip)`
with a `case` on `(peek)`. On an opening parenthesis consume it and call
a new local function `items`. Signal an error on end of input or a stray
closing parenthesis. Otherwise read an atom as before.

Write `items` before reading on. It owns the matching close parenthesis.
It may call `datum` on each element, even when the element is a list.
This is why we used `labels`, whose local functions may call one another.

```lisp
(1 () (2 -3) ())
; read => (1 NIL (2 -3) NIL)
```

One serviceable first version is recursive.

```lisp
(items ()
  (skip)
  (cond ((null (peek)) (error "Unclosed list"))
        ((eql (peek) #\)) (take) nil)
        (t (cons (datum) (items)))))
```

In `#\)` the close parenthesis is a character. The next close parenthesis
ends the call to `eql`. This is a good moment to turn on syntax highlighting.

Trace `(1 () 2)`. At the inner close, `items` returns `nil`. The outer
call still owes us a cons whose car is that very `nil`. Using `nil` for
“no more objects” in the element loop would lose the empty list.
Using it for “no more characters” in `peek` is fine. A character can't
be `nil`.

### Pass 3 · A cdr of your choosing

The first version uses a host stack frame per element. Try switching
to a loop. Push each object onto a temporary list named `backwards`.
When you find a close, return `(nreverse backwards)`. Now handle a bare
dot. Demand a preceding element, read one tail, skip whitespace and
require a close immediately.

Pause with `(a b . c)` just after you've read `c`. You have `(B A)`
and `C`. Which of the following builds the right result?

```lisp
(reverse (cons 'c '(b a)))
(nreconc (list 'b 'a) 'c)
```

The first makes `(A B C)`. The second reverses the fresh spine and
attaches `C` directly as its last cdr. Use `nreconc` only on cells you
own. In particular, don't destructively reverse a quoted constant.

```lisp
(a b . c)
; read => (A B . C)
```

```lisp
(a . (b . (c . ())))
; read => (A B C)
```

Finish by teaching `skip` to consume a semicolon through the end of
its line, then resume skipping. Add two prefix cases in `datum`. A
single quote consumes itself and returns `(list 'quote (datum))`.
For `#'` use `function` in place of `quote`. Reject other `#` syntax.

```lisp
'(+ 1 ; still data
    2)
; read => (QUOTE (+ 1 2))
```

```lisp
#'car
; read => (FUNCTION CAR)
```

The host printer may abbreviate the lists again. Inspect
`(car (my-read "'x"))` to see the actual first element. Compare the
[standard single-quote rule](https://www.lispworks.com/documentation/HyperSpec/Body/02_dc.htm)
and [sharpsign dispatch table](https://www.lispworks.com/documentation/HyperSpec/Body/02_dh.htm)
with the two cases you just wrote.

## Try to break it

Try `()`, `(a . nil)`, `(. a)`, `(a . b c)`, an isolated quote and
`(a ; )`. Only the first two should succeed. In the last case the
comment ate the close. If it hangs, find a branch of your loop which
can repeat without consuming a character or returning.

Run `(practice :read)` to check your reader against all five marked examples.
Compare your result with [the complete reader](../src/reader.lisp).
Then call `(my-read "(+ 1 2)")`. You have built a perfectly respectable
three-element list. We still owe ourselves an explanation of 3.

[Next · The argument we didn't evaluate](02-calculator.md)
