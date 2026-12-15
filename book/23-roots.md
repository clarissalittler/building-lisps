# 23. Where do we start looking?

Yesterday we stopped the machine, chose a result to keep and
followed the arrows from it. I'm afraid we picked a particularly
convenient time to stop. In practice we ask for space when
we're in the middle of making something.

Let's give the machine enough room to make two little lists
and then run out just as we're about to put them together.
Nobody can point to the result yet. How do we save the pieces?

```lisp
(list (list 1) (list 2))
; heap => ((1) (2))
```

At the instant we're about to allocate the two outer pairs, where
is the only reference to the list containing 1?

Set a breakpoint mentally at `CALL`. The operand stack has the two
arguments and the function on it. Now read the first few lines of
the `:call` case in [heap-vm.lisp](../src/heap-vm.lisp). We've popped
the arguments into a host variable called `args` and cleared the old
result. Looking through the registers now would be a bit late.

A *root* is a reference we can get to directly from outside the
managed heap. In this example one of our roots is in a piece of
host bookkeeping that didn't even exist a moment ago.

The difficulty is that the collector is part of the program
whose memory it's inspecting. A call to `list` can trigger a
collection halfway through implementing `list`. It would be
quite nice if the collection could wait until we had a finished
pair to show it. Unfortunately the reason we called it was that
we had nowhere to put the pair.

We do have a little freedom. We can choose **which instant**
in the implementation of `list` we'll allow the interruption.
If we can get all the storage we need at that instant, we can
spend the rest of the operation building the list without
worrying about another interruption.

## Decide when the collector may run

In this implementation the only ordinary way into the collector is
`reserve`. An operation about to allocate asks for all the positions
it will need in one go. If there isn't enough room, the collector
runs. If there still isn't enough room, signal `heap-full`. Otherwise
the operation can finish its allocations without another collection.

We call such a place a *safe point*. There is a catch in the name.
It becomes safe only after we arrange to make every needed reference
visible to the collector.

Look at the implementation of `build-spine`, the helper for `list`,
`append` and a couple of other operations.

```lisp
(let ((roots (cons tail items)))
  (reserve m (length items) roots)
  (let ((result (first roots)))
    (dolist (x (reverse (rest roots)) result)
      (setf result (new-pair (heap-of m) x result)))))
```

The first `cons` allocates host bookkeeping. The last line
allocates a guest pair. The first element of `roots` holds the tail
we'll attach to the new spine. For `list` that's `nil`. For `append`
it's the last argument.

Why read `(first roots)` again when `tail` was right there? If the
collector moves that tail it can put the new address into the car of
our host list. It has no way to assign to the caller's private local
variable. This rule is worth writing down.

**After a collection, use the values from the places the collector
updated.** Keeping an object alive and keeping a usable reference to
it are two obligations.

```lisp
(let ((tail (list 40 2)))
  (let ((xs (append (list 'answer) tail)))
    (list xs (eq tail (cdr xs)))))
; heap => ((ANSWER 40 2) T)
```

## Audit the machine

Make a copy of this table and cross off the rows as you implement
`visit-roots`. A visitor takes a word and returns its replacement.
For mark and sweep, that will be the very word you handed it.

| Place to look | What could be there? |
| --- | --- |
| Session functions and macros | Closures created in earlier input forms |
| Session specials | Global values, including lists and closures |
| Current registers | Lexical frame, arguments, operands and dynamic cells |
| Result register | Zero, one or many words |
| Saved registers | A caller halfway through evaluating its arguments |
| Control record keys | A catch tag that is itself a pair |
| Pending results | The answer we're carrying through a cleanup |
| Temporary roots | Values taken out of the machine while allocating |

There is an equally important list of things to leave alone.
A program counter of 13 is an offset. It doesn't denote the pair at
index 3. An instruction's argument count of 3 doesn't denote a closure.
We know where guest values live from the layout of the machine. We
only examine tag bits in those places.

## Lab · A reference in transit

In Chapter 19 we put an answer somewhere safe while a
cleanup borrowed the result register. A number made that
rather easy. Let's send two freshly allocated lists instead
and have the cleanup ask the collector for more space.

```lisp
(let ((tag (list 'finish)))
  (multiple-value-list
    (catch tag
      (unwind-protect
          (throw tag (values (list 40) (list 2)))
        (list 8)
        (list 9)))))
; heap => ((40) (2))
```

When the second cleanup form allocates its list, the two results
are in a pending transfer. The first cleanup form has already
replaced the result register. Try leaving the pending results out
of the walker in a scratch copy and running this with the copying
collector in stress mode. You'll probably discover the omission at
a later dereference. The broken operation was the earlier collection.

For a normal return through `unwind-protect` the resume record carries
a plain host list of words. A nonlocal exit carries a `transfer`
structure whose results field holds that list. Check both paths in
[heap.lisp](../src/heap.lisp).

```lisp
(unwind-protect (list 'still 'here)
  (list 'discarded)
  (list 'also 'discarded))
; heap => (STILL HERE)
```

The stack links themselves are host conses. The objects referred to
by guest words in those stacks are ours to manage. If that distinction
ever seems unnecessarily fussy, try treating the program counter as
a root for an afternoon.

[Next · Mark once, sweep once](24-sweep.md)
