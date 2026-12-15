# 29. One location, two functions

We've worked out *which* bindings to take along. What exactly
are we going to pack? Write 40 on each of two slips of paper.
Give one to `up` and the other to `see`. Now ask `up` to add
one and `see` to report the answer. We seem to have lost an
update without losing a single variable.

One slip of paper would have done nicely if both functions
could reach it. That's what we'll arrange. Then we'll try the
[experiment](../examples/keep-up.lisp) we promised ourselves
in Chapter 27. Keep `up`, drop `see` and count what survives.

```lisp
(let* ((n 40)
       (up (lambda () (setq n (+ n 1))))
       (see (lambda () n)))
  (car (list up see)))
```

```sh
sbcl --script tools/compare.lisp examples/keep-up.lisp
```

Look at the first two rows, `BASE` and `FLAT`. We allocated five
objects and kept three in the original machine. Now we allocate
six and keep two. Exactly which two?

```text
Old                      New

up ──► frame              up ──► box
        n    40                   40
        up   ──► up
        see  ──► see ──► frame
```

Let's make sure the two functions still agree about `n` when
we keep both of them. There's a third interested party here.
The function that created the closures can change `n` too.

```lisp
(let* ((n 40)
       (up (lambda () (setq n (+ n 1))))
       (see (lambda () n)))
  (setq n 41)
  (list (funcall see) (funcall up) n))
; opt => (41 42 42)
```

There's a cheaper-looking picture you might have drawn. Put
the integer 40 in a spare field of `up`. After all, that's
the only closure we're keeping in `keep-up.lisp`. Remove the
`car` in that program so the caller gets both closures. Put a 40 in each.
Run `up` once. How does the 40 in `see` find out?

What we can safely copy into both closures is the **address**
of the 40. We'll put the integer in a little object of its
own, called a *box*. That object costs us one allocation at
the start. It also gives the collector permission to take
back the rest of the frame as soon as we're done with it.
That's how we can allocate more objects and end up keeping
fewer.

## Give the function another argument

Imagine writing the increment function by hand as a closed
procedure. The operations here are pseudocode.

```text
up(environment):
    box = environment[0]
    write(box, read(box) + 1)
    return read(box)
```

The function gets an extra argument containing the locations it
needs. A function value packages that argument with the code.
Turning a program with lexical nesting into code with these explicit
environments is *closure conversion*. Our earlier implementation
had an implicit argument too, the link to the entire parent frame.
Here we make the contents of each environment explicit at compile
time. The [Common Lisp description of function](https://www.lispworks.com/documentation/HyperSpec/Body/s_fn.htm)
gives us examples to try with either representation.

We already have two perfectly serviceable layouts in our heap.
Use a one-slot frame with no parent for the box. Extend the closure
vector to hold zero or more box references after the code pointer.
Check `visit-fields` in [heap.lisp](../src/heap.lisp). Why don't
we have to edit either collector?

## Where does the hidden argument go?

At entry, put the ordinary locals first, followed by the incoming
boxes, in the order determined by `chunk-free`. Return to our nested
adder. The middle lambda's frame looks like this, omitting the header
and the empty parent field.

| Index | Contents |
| ---: | --- |
| 0 | Box for the parameter `y` |
| 1 | Box for `x` received from the creator |

The innermost closure needs `x` and then `y`. Its `sources` vector
is `#(1 0)`. Those numbers are indices into the **creating**
frame. When the innermost function runs it has no locals. Its
`CELL 0` reads `x` and `CELL 1` reads `y`. We use two different
numberings even though this example involves only two boxes.

Write `flat-index`. A local address keeps its old slot number.
For an outer address add the local count to its position in
`chunk-free`. To construct a child's source vector, shorten each
distance by one and apply `flat-index` in its parent. Compare with
[lower-chunk](../src/conversion.lisp).

## When should we create the boxes?

A box for a variable is easy to imagine once we know the
initial value to put in it. What about the function bindings
of `labels`? Try to pick which of these two functions to
make first. Each wants something belonging to the other.

```lisp
(labels ((even-step (n) (if (= n 0) t (odd-step (- n 1))))
         (odd-step (n) (if (= n 0) nil (even-step (- n 1)))))
  (list (even-step 8) (odd-step 8)))
; opt => (T NIL)
```

While constructing `even-step`, the machine has yet to make
`odd-step`. It can still have a box ready for it. Allocate the
local boxes on entry, before we start initializing any of the
bindings. Both closures can now refer to the right places. Later
`SET-CELL` instructions fill them in.

Try moving the allocation into `SET-CELL` in a scratch implementation.
Even a second ordinary assignment can now separate a writer from
its reader. New activations need fresh boxes. New assignments to
an existing binding need the old one.

## Lab · Allocate under duress

Read [install-flat-frame](../src/flat.lisp). Reserve the frame
and its fresh boxes together. Incoming boxes may move during the
reservation. Pass them as temporary roots. Copy them into the frame
after `reserve` returns. Then run this with `opt copy 24 stress`
as the arguments to `run.lisp`.

```lisp
(defun counter-from (n)
  (lambda () (setq n (+ n 1))))
(let ((a (counter-from 10)) (b (counter-from 20)))
  (list (funcall a) (funcall b) (funcall a)))
; opt => (11 21 12)
```

We box every captured binding, even a parameter that is never
assigned again. Try finding a case in which copying the value
directly would be safe. Remember the half-built pair of mutually
recursive procedures before deciding what counts as an assignment.

[Next · Does anybody need a function object?](30-escape.md)
