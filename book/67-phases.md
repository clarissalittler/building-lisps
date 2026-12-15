# 67. When does the macro exist?

If I write a function on page one and call it on page two,
I expect it to be there. Now suppose I call it *while
compiling* page two. Has anybody actually executed page one?

```lisp
(defun helper () 42)
(defmacro answer () (helper))
(answer)
; interactive sessions only
```

There's a trap in that example. Try the three commands below
with the program on standard input, omitting the expectation
comment.

```sh
sbcl --script run.lisp cl
sbcl --script run.lisp vm
sbcl --script run.lisp file
```

The first two give me 42. The last complains about an
unbound function named `helper`. The ordinary VM command
compiles a top-level form and runs it before reading the
next one. The file compiler collects code to run *later*
in a fresh session. It makes the macro available to the
compiler. The preceding `defun` supplied code for the loader.

Change just the second line of the program to
`(defmacro answer () '(helper))`. Try to account for
the effect of that one quote.

```lisp
(defun helper () 42)
(defmacro answer () '(helper))
(answer)
; unit => 42
```

We still have a call to `helper`. This time the macro
hands that call back to the compiler as a piece of source.
The compiler can quite happily write a `GLOBAL` instruction
for a name it has never seen. When the loader finally gets
to that instruction it has already installed the definition
on page one. In the original version we wanted the compiler
to receive the number 42, so somebody had to do the work
of calling `helper` a good deal earlier.

## A helper for the compiler

Imagine handing the compiled file to somebody else. What
will they need `helper` for? If expansion has already put
42 in the file, our customer can get along very nicely
without it. We, on the other hand, need it before we can
finish making the file. Let's put that distinction in the
source.

```lisp
(eval-when (:compile-toplevel :execute)
  (defun helper () 42))
(defmacro answer () (helper))
(answer)
; unit => 42
```

We gave the helper two jobs. Define it during file
compilation and also when executing the source directly.
The loaded program has no call to `helper` left in it.
What happens if you move the call into the expansion by
changing the macro body to `'(helper)`?

In [compile-unit](../src/phases.lisp) keep a compiler session
and a list of chunks. In [load-unit](../src/phases.lisp)
run the accumulated chunks in order in a new VM session.
There is no disk format yet. At a host prompt you can keep
the list, inspect it with `listing` and load it twice.

## Before there's even a list

Let's add a notation of our own. I want `@ready` to read
as `(quote ready)`. At what point must the implementation
of the at sign be available?

```lisp
(eval-when (:compile-toplevel :execute)
  (set-macro-character #\@
    (lambda (input ch)
      (list 'quote (read input t nil t))))
  (defun build-label (name)
    (list 'list (list 'quote name) 42)))

(defmacro label-for (name) (build-label name))

(eval-when (:load-toplevel :execute)
  (defparameter *message* @ready))

(list *message* (label-for answer))
; unit => (READY (ANSWER 42))
```

```sh
sbcl --script run.lisp file < examples/phase-demo.lisp
```

The [reader hook](https://www.lispworks.com/documentation/HyperSpec/Body/f_set_ma.htm)
runs as a guest function. Its first argument gives access
to the current reader and its second is the character that
triggered the call. Our small stream interface supports
one operation, recursively reading the next datum while
the hook is active. Try `@(a b)`.

Read one complete top-level form, process it and only
then read the next. Reading the whole file into a list
of forms before doing any expansion would break the
experiment. Putting the installation and the first use
inside the *same* `progn` also fails. We have to read the
closing parenthesis before we can execute any part of it.

## Trace two sessions

| Point | Compiler session | Load session |
| --- | --- | --- |
| First `eval-when` | Installs the reader and `build-label` | Neither definition requested |
| `defmacro` | Installs `label-for` | A chunk will install it again |
| Second `eval-when` | Reads `@ready` and emits a definition | Initializes `*message*` |
| Last form | Expands `label-for` with `build-label` | Evaluates the resulting list expression |

A small wrinkle is worth trying. After loading the unit,
could we compile a *new* use of `label-for` in the loading
session? The macro definition is there. Its helper isn't.
Add `:load-toplevel` to the first situation list and repeat
the experiment. Which other piece of state comes along?

The [top-level processing rules](https://www.lispworks.com/documentation/HyperSpec/Body/03_bca.htm)
and [eval-when](https://www.lispworks.com/documentation/HyperSpec/Body/s_eval_w.htm)
cover more contexts than our driver. Concentrate on the
three situations it models. Try predicting both values here.

```lisp
(eval-when (:compile-toplevel) (defparameter *stamp* 7))
(defmacro stamp () *stamp*)
(eval-when (:load-toplevel) (defparameter *stamp* 8))
(list (stamp) *stamp*)
; unit => (7 8)
```

## Lab · Change one decision

Take the `with-it` experiment from Chapter 62. Give it two
implementations, one using a syntactic closure with an
exception and one using a rule whose caller supplies the
binder. Then answer these questions about both versions.

* Can the reader of a call tell which name will be bound?
* Can a local binding change the macro's choice of helper?
* Which pieces of the call might be evaluated more than once?
* Which definitions have to be available before we can expand it?

The hard part about picking a macro system is saying which
of those choices the caller should have to think about.

We've now built two sessions with quite different contents
from a single file. If I close the process, which of those
definitions do I expect to find when I come back? What
ought to happen to a closure over a cell in that session?
Before we save anything, we'd better decide what it means for
two files to be talking about the same name.

[Next · Whose X is it?](68-packages.md) · [Contents](../README.md)
