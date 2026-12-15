# 54. One name, two readers

Here's something I couldn't do with the little object system
we built for conditions. I want to ask two quite different
objects for a line number. One is an instruction in a program.
The other is a complaint about the program.

```lisp
(defclass instruction ()
  ((source-line :initarg :line :reader line-of)))

(define-condition bad-instruction (error)
  ((location :initarg :line :reader line-of)))

(let ((i (make-instance 'instruction :line 12))
      (c (make-condition 'bad-instruction :line 19)))
  (list (line-of i) (line-of c)))
; clos => (12 19)
```

In Chapter 48 we could make either reader by closing over the
name of a slot. Installing the second reader under the same
name would have been a problem. Which slot should it look for?

Think of a caller with a mixed list of instructions and
complaints. It wants to sort them by line number. We could
teach the sorting routine the slot names `source-line` and
`location`. We'd then have to go find that sorting routine
the next time we added something with a line number.

Instead, let's leave the knowledge of how to extract the
line number next to each class definition. When we look
up `line-of` we'll get one callable object that keeps
both pieces of knowledge. It can't finish choosing what
to do until we've supplied the object whose line we want.
That delay between looking up a function and choosing a
body is the beginning of our generic function implementation.

## Back at the interpreter

Use `sbcl --script run.lisp cl` with a whole example on
standard input. Start a new session for each marked example.
Use `sbcl --script run.lisp repl` when you want to keep the
classes around. We'll add and replace methods in a live
session. To change a class definition in this implementation,
start a fresh one.

A `; clos =>` line gives an answer we check on the interpreter
and SBCL. A `; mop =>` line checks a guest extension, including
inspection functions that ANSI Common Lisp doesn't require.
Both sets are available through `(practice :clos)` in the
[workbench](../workbench.lisp).

## What belongs to a class?

Can we tell two things apart when the only thing we know
about them is that they're instances of the same class?
Let's give the class no slots at all so we can't cheat by
comparing the contents.

```lisp
(defclass strategy () ())
(let ((a (make-instance 'strategy))
      (b (make-instance (find-class 'strategy))))
  (list (eq a b)
        (eq (class-of a) (class-of b))
        (class-name (class-of a))
        (typep b 'standard-object)))
; clos => (NIL T STRATEGY T)
```

Draw two boxes with an arrow out of each one to the same
class record. Add an entry to the session's class table
pointing at that record. `find-class` follows the table entry.
`class-of` follows the arrow in an instance. Class names are
symbols. A class is itself an object.

In [classes.lisp](../src/classes.lisp) begin with `guest-class`,
`guest-instance` and `allocate-guest`. Leave the slot lists
empty. Give each class its own name and direct parents. When
`defclass` specifies no parents, supply `standard-object`.
Our little hierarchy ends at `t`.

```lisp
(defclass policy () ())
(defclass cautious (policy) ())
(let ((p (make-instance 'cautious)))
  (list (typep p 'policy) (typep p 'cautious)
        (typep p 'condition) (find-class 'absent-class nil)))
; clos => (T T NIL NIL)
```

For now follow a single parent at a time. Store the list of
classes you visited, starting with the class itself. A type
test for a class asks whether it occurs on that list. Chapter
56 will make this work for several parents.

## Lab · How far can an empty object take us?

Define `keep-identities` and `drop-identities` as subclasses
of `policy`. Make an instance of each. Write a function that
decides whether to replace `(+ 0 x)` with `x` by testing the
policy with `typep`. Give it a subclass of `drop-identities`.

Now add a strategy that also folds products of integers.
Count the places you would have to edit if every operator
in the simplifier did its own type testing. Keep that list.
In Chapter 60 we'll make this exact change while the
simplifier is running.

[Next · A place for a value](55-slots.md)
