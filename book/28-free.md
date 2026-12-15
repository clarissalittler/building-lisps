# 28. A variable nobody reads

We left `up` keeping an entire frame alive just to get at `n`.
I'd like the compiler to make a shopping list for each function.
When we build a closure, we'll give it just the bindings on its
list. If we get the list right, keeping `up` need no longer
keep `see`.

Here's a plausible first attempt. Look through the instructions
for a function and write down every variable it reads from an
enclosing frame. Try that rule on `make-adder` below. Be rather
strict about which function each instruction belongs to.

```lisp
(let ((x 41))
  (let ((make-adder (lambda (y) (lambda () (+ x y)))))
    (let ((add (funcall make-adder 1)))
      (funcall add))))
; opt => 42
```

Which instructions in `make-adder` read `x`? None. Which
instructions in the function it returns read `x`? There's one.
What happens if we throw away `x` on the grounds that
`make-adder` doesn't use it?

Our old machine happens to get this right. By keeping a link
to the entire enclosing frame it keeps `x`, just as it kept
the unused observer of our counter. In Chapter 22 that seemed
rather extravagant. Here it's the only reason the program runs.

Imagine trimming the frame at the instant we make `make-adder`.
The innermost function doesn't even exist yet. Nobody has
supplied a `y`. But at some point we're going to ask `make-adder`
to build a closure for which it can supply every ingredient
except `x`. Unless we give it `x` now, where will it get it then?

That suggests working backward. Start with the last function
we'll create. Make a list of the things its creator has to
supply. Then ask the same question of the creator.

## Start with addresses

Run these two commands from the repository root. We're going to
look at the function *before* applying it.

```sh
sbcl --script run.lisp dis '(let ((x 41)) (lambda (y) (lambda () (+ x y))))'
sbcl --script run.lisp plan '(let ((x 41)) (lambda (y) (lambda () (+ x y))))'
```

`dis` gives us the Part IV listing. Near the end, find `LOAD (2 . 0)`
and `LOAD (1 . 0)`. The innermost lambda has no parameters. One
frame out, slot zero holds `y`. Two frames out, slot zero holds `x`.
The compiler has already settled which binding each name denotes.
Let's take advantage of that.

A variable occurrence is *free* in a lambda if the lambda uses a
binding established outside it. We are interested in the lexical
ones. Our globals and special variables already have lookup
instructions of their own. The same analysis works for references
to local functions and to the tokens used by `return-from`.

Draw three boxes on a piece of paper, one per chunk. Starting at
the innermost one, write down every distinct address with a
positive distance used by `LOAD`, `STORE` or `ESCAPE`. A procedure
can use a binding solely by assigning to it.

```lisp
(let ((n 0))
  (let ((write-it (lambda (x) (setq n x))))
    (funcall write-it 42)
    n))
; opt => 42
```

## Work outward

When you finish a child, take its list to the parent. For each
address `(d . i)` there are just two cases.

* If `d` is one, the parent owns slot `i`. Mark it for shared
  storage. We'll call that storage a *box*.
* If `d` is greater than one, the parent needs to bring in
  `(d - 1 . i)` from further out. Add it to the parent's free
  list if it isn't there already.

Here “free” means free in the expression. We can leave the
allocator's list of vacant positions alone for a few pages.

| Chunk | Free addresses | Locals to box |
| --- | --- | --- |
| Inner lambda | `(2 . 0)`, `(1 . 0)` | None |
| Middle lambda | `(1 . 0)` | Slot 0, the binding of `y` |
| Top level | None | Slot 0, the binding of `x` |

Read the three lines beginning with `free` in the `plan` listing.
They appear in the opposite order. Cover up the `sources` column.
We'll work it out in Chapter 29.

## Lab · Implement the walk

In the [workbench](../workbench.lisp), started with
`sbcl --load workbench.lisp`, write `my-find-captures`.
It takes a chunk, sets `chunk-free` and `chunk-boxed`, and returns
the free addresses. Use the following skeleton for visiting the
instructions. Recur on the operand of `:close`.

```lisp
(loop for pc from 0 below (here code) by 3 do
  (multiple-value-bind (op arg) (decode code pc)
    (case op
      ((:load :store :escape) ...)
      (:close ...))))
```

Use `equal` to compare addresses. Two conses made on separate
visits can describe the same location. Keep the first occurrence
of each address to reproduce the listing. Now try this from the host
prompt after `(in-package :building-lisps)` and `(reload)`.

```lisp
(let ((top (compile-one "(let ((x 41)) (lambda (y) (lambda () (+ x y))))"
                        (new-vm-session))))
  (my-find-captures top)
  (list (chunk-free top) (chunk-boxed top)))
```

Expect `(NIL (0))`. Check your work against
[find-captures](../src/conversion.lisp). Then change the inner
lambda to `(lambda (x) (+ x y))`. Which slot no longer needs a box?

```lisp
(let ((x 41))
  (let ((make-adder (lambda (y) (lambda (x) (+ x y)))))
    (list x (funcall (funcall make-adder 2) 5))))
; opt => (41 7)
```

The outer `x` is still very much in use by the surrounding program.
Neither lambda has any use for it.

[Next · One location, two functions](29-boxes.md)
