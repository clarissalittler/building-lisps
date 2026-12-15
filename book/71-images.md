# 71. Save the ring

I'd like to stop Lisp for the night and pick up my counter
in the morning. Repeating the definition would give me a
brand new counter. Even writing down its last value leaves
me with some work to do. I have two functions, and whatever
one of them changes the other has to be able to see.

Let's make it particularly easy to detect a bad copy.
We'll put both functions in the car of a pair and point
the cdr back to the pair itself. Now we have two tests of
identity, one we can make with `eq` and one we can make
by changing the counter.

A perfectly reasonable first attempt at saving a Lisp object is to
print it to a file. Try printing [this one](../examples/ring.lisp)
on paper.

```lisp
(defparameter *ring*
  (let ((n 40) (ring (cons nil nil)))
    (rplaca ring (list (lambda (x) (setq n (+ n x))) (lambda () n)))
    (rplacd ring ring)
    ring))
(eq *ring* (cdr *ring*))
; bounded => T
```

We've added two destructive pair operations to the bounded VM.
Each checks the tag, writes a field and returns the original word.
The last write makes following the cdr an unusually uneventful
way to spend the rest of the afternoon.

Even a printer that handles cycles has a second problem. The
closure you get from `export-words` is a display object. Where
did the binding of `n` go?

Let's agree on what an honest copy of this object would
look like. After loading it, we should be able to ask for
the cdr a hundred times and get back to the very same
pair. More subtly, if we change `n` through one function,
the other function had better see the change. If we give
each function its own copy of the number 40, the reader will go on
reporting 40 no matter how many times we call the writer.

We've solved a good part of this problem already. Our
copying collector could take a graph apart, move it and
put all the arrows back in the right places. The wrinkle
here is that the new heap won't even exist until tomorrow.
We can't yet write down a destination address. What we
*can* write down is a promise that two references with
the same number will be resolved to the same object.

## Start inside the heap

Work in the linked-frame machine of [Chapter 22](22-counter.md).
Stop between top-level forms. Take the word directly from the
session's special binding for `*ring*`. We're going to save the
graph reachable from **one root**. Follow `freeze-root` in
[image.lisp](../src/image.lisp) with two empty columns on paper,
one for discovered addresses and one for finished rows.

1. Give a new address the next row number **before** following
   its edges. Queue the address. Subsequent encounters yield the
   same `(:ref number)`.
2. Copy the object's fields. Apply `visit-fields` to the copy.
   Untag integers so 40 is written as 40. A reference to row 40
   has a different printed representation.
3. At a closure, separately save the code name, slot count and
   decoded instruction listing. Recur into the code of `:close`.
   The collector skips that field because a chunk belongs to the host.
4. Stop when the number of finished rows catches up with the queue.

On input, allocate **all** the rows, then patch their fields through
the new address vector. Reverse the two steps on paper. At what
point would you need an address that didn't exist yet?

```sh
d=$(mktemp -d)
sbcl --script tools/image.lisp save "$d/ring"
sbcl --script tools/image.lisp restore "$d/ring"
```

The first process exits. The second installs the rows in a fresh
copying heap and forces collections. The `image` examples in the
book start from the same restored graph in memory.

```lisp
(list (eq *ring* (cdr *ring*))
      (funcall (car (cdr (car *ring*)))))
; image => (T 40)
```

## Lab · What did we leave out?

Draw the suspended search from [Chapter 40](40-search.md).
Saving its frontier would require the suspended control records
and their environments. This format knows pairs, linked frames,
closures and immediate data. It omits live calls, other globals,
the literal cache and the package registry. We reject compound
constants in saved code. A closure referring to a global helper
needs that helper reinstalled. Files and sockets need reopening,
and foreign handles must be reacquired. Load only trusted images.
Disabling read-time evaluation still leaves executable instructions.

[Next · Inspecting a shared cell](72-inspector.md) · [Contents](../README.md)
