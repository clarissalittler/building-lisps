# 56. Which parent comes first?

A proofreader and an illustrator both have opinions about
the margins. If we're going to inherit them both, we'd
better decide whose opinion counts.

```lisp
(defclass proof ()
  ((margin :initform 2 :initarg :proof-margin)))
(defclass illustration ()
  ((margin :initform 5 :initarg :art-margin)))
(defclass page-proof (proof illustration) ())
(list (slot-value (make-instance 'page-proof) 'margin)
      (slot-value (make-instance 'page-proof :art-margin 8) 'margin))
; clos => (2 8)
```

There is one slot called `margin`. The first parent supplies
the default. Both parents contribute names for supplying an
initial value. Change the order of the parents and predict
which of the two answers changes.

Let's separate two questions that happen to be answered
on the same line. How many places are there to store a
margin? One. How many declarations have something to tell
us about that place? Two. If we simply threw the second
declaration away when we encountered a repeated slot name,
we'd lose the ability to specify `:art-margin`. If we
allocated two places, `slot-value` would need more than
the name `margin` to say which one it meant.

So first we'll put the classes in order. Then, for each
slot name, we'll gather the declarations we find along
the way. Some properties need the first answer we find.
Others need a contribution from everybody.

## Make a list of constraints

We'll compute a *class precedence list* for each class when
we define it. Every class precedes its direct parents and
those parents occur in the order given in its definition.
We can express the constraints on a sheet of paper by writing
one row for each class and putting arrows between neighbors.

Try a slightly larger example. Each letter below names a
class. All four classes above `e` ultimately inherit from
`standard-object`.

```lisp
(defclass a () ())
(defclass b () ())
(defclass c (a) ())
(defclass d (b) ())
(defclass e (c d) ())
(labels ((names (xs)
           (if xs (cons (class-name (car xs)) (names (cdr xs))))))
  (names (class-precedence-list (find-class 'e))))
; mop => (E C A D B STANDARD-OBJECT T)
```

```text
E → C → D
C → A
D → B
A → STANDARD-OBJECT
B → STANDARD-OBJECT
STANDARD-OBJECT → T
```

Circle a class with no incoming arrows. Write it down and
erase its outgoing arrows. The first two choices, `e` and
`c`, are forced. Now `a` and `d` are both eligible.

Here's the [Common Lisp tie rule](https://www.lispworks.com/documentation/HyperSpec/Body/04_cea.htm).
Read the list you've written so far **backwards**. Pick the
first class with an eligible direct parent and take that
parent. We encounter `c` before `e`, so `a` comes next.
We can't take `standard-object` yet. It still has an arrow
coming in from `b`.

In [precedence-list](../src/classes.lisp) the list called
`chosen` is already backwards because we used `push`.
Reuse the parents' precedence lists to collect the set of
classes. When constructing the arrows use only the *direct*
parent lists. A tie broken earlier in a different computation
needn't become a constraint here.

### Can a subclass reverse a tie?

Keep the definitions above. Add these two classes.

```lisp
(defclass f (d a) ())
(defclass g (e f) ())
```

What happens to the relative order of `a` and `d` in `g`?
The local order of `f` forces `d` before `a` even though
we chose `a` first in `e`. Repeat the `labels` form above
with `g` in place of `e`. The [method test](../tests/object-tests.lisp)
near the end of the file gives us a way to observe the
difference on both our interpreter and SBCL.

## Try to break it

```lisp
(defclass north () ())
(defclass south () ())
(defclass up (north south) ())
(defclass down (south north) ())
(defclass impossible (up down) ())
```

Run that in the guest REPL. At some point we have classes
left and nobody eligible. Draw the two arrows that make
further progress impossible. Try `(find-class 'impossible nil)`.
An unsuccessful definition should leave the table alone.

## Lab · A diamond

Suppose both parents got their margin from the same ancestor
and only the second parent bothered to change it. If we ask
the first parent for its answer, will we ever notice the
change? Draw both routes back to `root` before looking at the
precedence list.

```lisp
(defclass root () ((n :initform 1 :reader root-n)))
(defclass left-arm (root) ())
(defclass right-arm (root) ((n :initform 2)))
(defclass diamond (left-arm right-arm) ())
(root-n (make-instance 'diamond))
; clos => 2
```

If we walked down the left branch looking for a default,
we'd get to `root` before `right-arm`. Why can't that happen
in a legal precedence list?

Implement `effective-slots` by visiting the *direct* slot
definitions in precedence order. For each name collect all
the initargs and keep the first default procedure you find.
Repeat the diamond with `:initform nil` on the right. This
time the existence of the procedure itself matters.

[Next · A function with several bodies](57-generics.md)
