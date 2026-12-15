# 24. Mark once, sweep once

It would be convenient if we could decide whether to keep a
pair by asking whether anything points to it. Here's a pair
that can arrange to pass that test indefinitely.

We'll make its cdr point back to itself. First we'll let the
machine hold the pair as its answer. Then we'll take the
answer away. The pair itself won't change at all. What should
a collector do differently on the two visits?
We'll use the host to make the cycle so you can see the exact
field we change. In [Chapter 71](71-images.md) we'll use the
guest's `rplacd` to make a considerably more interesting one.
Load `workbench.lisp` and enter
`(in-package :building-lisps)`.

```lisp
(defparameter *s* (new-heap-session :capacity 3 :library nil))
(defparameter *m* (make-machine :session *s* :registers (make-registers)))
(defparameter *h* (heap-of *m*))
(defparameter *p* (new-pair *h* (integer-word 17) nil))
(setf (svref (object-at *h* *p*) 2) *p*)
(setf (machine-results *m*) (list *p*))
(collect-heap *m*)
```

The answer is zero. That's how many positions we reclaimed. Now try

```lisp
(setf (machine-results *m*) nil)
(collect-heap *m*)
```

The answer is one. We didn't have to break the cycle. The host
variable `*p*` still contains the old word. It's no longer a usable
guest reference. Our collector doesn't trawl through all of SBCL's
variables on the off chance that one of them is important to us.

The pair didn't change between the two collections. In
particular it had a reference to itself both times. Counting
the arrows into the pair would still leave us with one reason
to keep it. The question the collector asked was whether
there was a path *from a root* to the pair. An arrow that
begins at an object we've already lost can't help us find it.

Here's a delightfully wasteful way to reclaim one pair.
Start by assuming that every position in the entire heap can
be reused. Walk out from the roots and cross off every position
you can get to. Whatever's left is ours. We'll call the
crossing off *marking* and the trip through the heap to pick
up our winnings *sweeping*.

## Write the marker

The job is graph traversal. Allocate a bit vector the size of the
arena, initially filled with zeros, and make an empty worklist. Write
a function `shade` of one word. For an immediate, return it. For a
reference, check that it denotes an allocated object of the right
kind. Use its index to look in the bit vector.

* If the bit is clear, set it and put the index on the worklist.
* In either case, return the original word.

Call `visit-roots` with this function. Then repeatedly take one
index and call `visit-fields` on the corresponding object with the
same visitor. The closure's code field belongs to the host, so we
skip it. We visit the captured frame. A frame offers its parent
link and each of its slots. A pair offers both fields.

```lisp
(visit-roots m temporary #'shade)
(loop while work for i = (pop work) do
  (visit-fields (aref space i) #'shade))
```

Why set the bit at discovery time? Suppose we required *all*
descendants to be finished before marking a node. Try the one-pair
cycle again on paper. At what point would we be entitled to put
down our pencil?

Our bit means “discovered.” The worklist holds the discovered objects
whose outgoing edges we haven't yet followed. When it's empty, every
edge out of a marked object leads to another marked object or an
immediate. Since we started at the roots, we have found the reachable
objects. See Cornell's [notes on tracing collectors](https://www.cs.cornell.edu/courses/cs4120/2023sp/notes/gc/)
for another way to keep track of those states.

## Write the sweep

Walk the entire vector, including the holes. For each **occupied**
position with a clear bit, do three things. Clear the entry, push its
index onto `arena-free` and decrement `arena-used`. The occupancy
test deserves a test case of its own. Sweep the empty heap twice.
Without that test you might give yourself the same free position
twice. The next two allocations could then refer to one object.

Before reusing slots, remove dead entries from the literal cache.
Use `refresh-literals` with a function that returns a word if its bit
is set and `nil` otherwise. Chapter 26 will give us the reason for
that rather mysterious table.

Check your answer against [mark-and-sweep](../src/collectors.lisp).
You can omit the calls to `gc-event`. They record the illustrations.

## Plug it into the machine

In `work/my.lisp` name your function `my-sweep` and give it two
arguments, the machine and the list of temporary roots. Get the heap
with `(heap-of m)`. The outer `collect-heap` handles statistics and
`reserve` handles failure. Your function should leave the heap
ready for allocation.

```lisp
(reload)
(practice-collector :sweep #'my-sweep 24)
```

The final argument selects just this chapter. Omit it to run every
marked example in Part V. To try the harness before writing your
version, substitute `#'mark-and-sweep`. It forces a collection at
every positive reservation, including while the library is loading.

```lisp
(let ((tail (list 'c)))
  (let ((a (cons 'a tail)) (b (cons 'b tail)))
    (list a b (eq (cdr a) (cdr b)))))
; heap => ((A C) (B C) T)
```

```lisp
(labels ((down (n)
           (if (= n 0) (list 'bottom)
               (progn (list n n) (down (- n 1))))))
  (down 8))
; heap => (BOTTOM)
```

The second example makes lists you can reclaim and call frames you
can't yet reclaim. The recursive call is in tail position. Our
compiler still emits an ordinary call.

## Lab · How little storage will do?

With `:library nil` try `(heap-source "(list 1 2)" s)` in a fresh
session of capacity 2, then 3. A call to the primitive `list`
requires two pairs. The top-level frame is already occupying one
position. The first run should signal `heap-full`. The second fills
the heap exactly.

Try `(progn (list 1 2) (list 3 4))` at capacity 3. The second list
also fits. The file runner splits this top-level `progn` into two
computations. The first frame and its two pairs can all go. Now
try `(let () (list 1 2) (list 3 4))`. This time the frame stays
live and the first two pairs can go.

[Next · Changing an address](25-copying.md)
