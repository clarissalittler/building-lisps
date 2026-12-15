# 25. Changing an address

Last chapter we found the live objects, then took a second
trip through the heap to find the rest. Suppose one object
survives in a million positions. That second trip is going
to take quite a while to accomplish something we can describe
in a few words. Keep this one, take everything else.

What if, as soon as we found the survivor, we put it somewhere
else? Then we could take back the entire old region at once.
We'd have to pay for that somewhere else, and we'd have to
repair the references to the survivor. Let's see exactly what
that trade buys us. Our implementation also clears the old
host vector so SBCL can reclaim its contents. Keep that extra
cost in mind if you time this experiment.

We'll give ourselves two equally large regions, called *semispaces*.
One holds the objects we're using. The other is empty. At collection
time we copy reachable objects to the empty region and change every
reference we find to point at the new copy. Next time, we exchange
roles.

In the [counter experiment](22-counter.md) select **Copying** and
keep the returned list. The first copy is from 5 to 6. The object
at 6 is a pair whose fields still point at 2 and 4. If we were to
clear the old space now, we'd have a lovely new pair with two
completely useless pointers.

## Three integers to start with

The new pair has given us two jobs. We have to find room for
the next copy and we have to remember which copies still have
old addresses in them. We could keep a separate list of work
to do. Instead, leave the copies in the order we made them
and run a finger along the row as we repair them.

For a heap of capacity 6 the first active half starts at 0. Let
`new`, `scan` and `next` all start at 6. Maintain this picture.

```text
new                 scan                 next                 limit
 | repaired objects  | copies to inspect  | vacant positions   |
 6                                                            12
```

Suppose a root refers to the pair at 5. Copy its vector into position
`next`, then advance `next`. Return a word pointing at the new
position, preserving the tag. The visitor's caller writes this word
back into the root. The old word was `4 * 5 + 1 = 21`. The new one
is `4 * 6 + 1 = 25`. In the replay a copy event shows the instant
the copy is made, just before its caller writes the new word.

Now ask `visit-fields` to visit the object at `scan`. For each
reference it finds, perform the same operation and update the field.
Once you're done with that object, increment `scan`.

```lisp
(loop while (< scan next) do
  (visit-fields (aref space scan) #'move)
  (incf scan))
```

The unexamined part of the new space is itself the queue. That's the
particularly nice idea in C. J. Cheney's [1970 paper on list compaction](https://people.cs.umass.edu/~emery/classes/cmpsci691s-fall2004/papers/p677-cheney.pdf).
Our queue holds positions in a vector. The objects stored there can
have different numbers of fields.

## We've already moved that one

Try the loop so far on the counter cycle. Once again we are about to
do an infinite amount of work, this time in a decidedly finite space.

Make a forwarding table indexed by an object's offset in the old
space. When we copy an object, record the new word there **before**
we scan any of its fields. If we encounter the same old address again,
return its forwarding word. It makes a difference even on an acyclic
graph.

```lisp
(let ((xs (list 40 2)))
  (let ((both (cons xs xs)))
    (list (eq (car both) (cdr both)) (car both))))
; heap => (T (40 2))
```

Without forwarding, the two fields might end up pointing to two
indistinguishable copies. Then `eq` would distinguish them.

Work out the forwarding table for the counter. Here's my answer
with both closures reachable from the returned list.

| Old | New | How we discovered it |
| ---: | ---: | --- |
| 5 | 6 | Result |
| 2 | 7 | Car of the result |
| 4 | 8 | Cdr of the result |
| 0 | 9 | Captured frame of the first closure |
| 3 | 10 | Car of the second pair |

Scanning the frame at 9 encounters two old addresses. Both already
have forwarding entries. Scanning the second closure finds its frame
has already moved too. Position 1 never got a forwarding entry.

## A second kind of repetition

The caller and callee can share a tail of the dynamic binding stack.
If we update a value in that tail while visiting the caller, we may
meet an **already updated** word while visiting the callee. It points
into the interval from `new` up to, but excluding, `next`. Return that
word unchanged. That's why the two halves have different addresses.

```lisp
(defparameter *saved-list* nil)
(defun use-it ()
  (let ((extra (list 1 2)))
    (list *saved-list* extra)))
(let ((*saved-list* (list 40 2)))
  (list (use-it) *saved-list*))
; heap => (((40 2) (1 2)) (40 2))
```

The second time we collect, old space begins at 6. Subtract its
base before indexing the six-element forwarding table. A test that
only collects once won't expose this bug.

## Lab · Alternate until something breaks

Implement `my-copy` using [the collector source](../src/collectors.lisp)
as a check. Remember to update the literal cache with the forwarding
table, clear the old half, change `arena-base` and set `arena-used`
to `next - new`. Increase `arena-moved` by that many copies.

```lisp
(practice-collector :copy #'my-copy 25)
```

Try calling this in a persistent guest session, then ask for `(tick)`
again after several unrelated allocations.

```lisp
(let ((n 39)) (defun tick () (setq n (+ n 1))))
(tick)
(list 'make 'some 'garbage)
(tick)
(tick)
; heap => 42
```

We spend twice the number of arena positions for the same usable
capacity. The live copies end up next to one another, and allocation
can advance an index. Our teaching implementation also clears the old
half to release host references and initializes a forwarding vector
each time. Both operations touch space proportional to capacity. Take
those costs into account before trying to infer a running time from
the number of objects copied.

[Next · A quotation that outlives the reader](26-boundary.md)
