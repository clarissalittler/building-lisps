# 72. Two paths to one binding

We've started another process and read the ring back in.
Suppose both functions came back with a copy of 40. Asking
for the score would tell us very little. Even asking the
function that adds two for its answer might leave us quite
satisfied. It's the *next* question that could give us a
nasty surprise.

Look inside the restored pair. Its car holds a list of two
functions. We'll call the one that changes the counter the
writer and the one that reports it the reader. Follow each
of them to the 40 in the drawing below. Do your fingers
meet before you let the writer run?

```lisp
; image lab
(let ((writer (car (car *ring*)))
      (reader (car (cdr (car *ring*)))))
  (list (funcall reader) (funcall writer 2) (funcall reader)))
; image => (40 42 42)
```

In the offline book, select a row or follow a field. Choose the
shared frame and call the writer. The two snapshots come from
[the restore process](../tools/image.lisp). Rewind switches back
to the first snapshot. Here's the same experiment on paper.

```text
*RING* = @0
@0 pair @1 @0
@1 pair @2 @3
@2 closure LAMBDA @4
@3 pair @5 NIL
@4 frame NIL @0 40
@5 closure LAMBDA @4
```

Try explaining that first line about @0 to someone who
hasn't seen the program. The first number names a row of
the notebook. The word `pair` tells us how to interpret
the next two entries. Its car lives on line @1. Its cdr
lives on the very line we're reading. We have just
described an infinite walk in a finite amount of space.

Notice also that there's no @ in front of 40. You can
follow the arrow to a closure, and then to a frame, but
you can't follow an arrow to 40. Here's a place where
the distinction we paid two tag bits for in Chapter 21
shows up in the way we present the object to a reader.

## Give the inspector a stopping rule

Write `inspect-root` against the rows from
[Chapter 71](71-images.md). Print one line per row. For
each edge, print its destination number and stop there.
A recursive pretty printer must decide how far to descend.
Our user can decide that by pointing at another row.

From @0, take car, then car again, then the environment.
That puts us at @4. Go back to @1. Take cdr, car and the
environment. We arrive at @4 again. Its first field is the
parent, which is empty. The two remaining fields are local
slots. One points back into the graph. Our old compiler
allocated storage for more than the variable either closure
needed. Which variable is keeping the pair alive?

Now find the second listing printed by `restore`. Only the
last field of @4 changed. There's a subtle trap here. The
copying collector ran several times. The numbers are discovery
order in a snapshot. We got the same order because we followed
the same edges. Comparing @4 across arbitrary snapshots as though
it were a permanent object identity would be a mistake.

## Lab · An impostor

Change the example so the reader closes over a second binding
also initialized to 40. The first call still looks fine. Predict
the last answer before running the writer. Which two destination
numbers differ? Try making the writer add zero. Now the result
test alone misses the bug, even though the inspector can still
show you exactly where the paths diverged.

Finally consider a live inspector retaining an actual heap word
between commands. Where would you register that word so a moving
collector could update it? Our detached snapshot has no such
obligation. It also can't mutate the running program.

[Next · A foreign call](73-foreign.md) · [Contents](../README.md)
