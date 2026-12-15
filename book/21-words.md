# 21. What does 13 mean?

At the end of Chapter 20 we left two closures with a perfectly good
counter between them. I'd like to know how much of the rest of the
program we have to keep around for that counter to work. First we
need to be able to count the objects.

We'll put a limit on memory and run the counter one more time.
The `heap` command uses a version of our machine with a fixed
number of places to put objects. Here we'll allow 32. When we
run out, `sweep` asks the machine to find places it can reuse.
Read the report alongside the answer. Could we have got away
with simply handing out the places in order and stopping at 32?

```sh
sbcl --script run.lisp heap sweep 32 < examples/counter.lisp
```

The answer is still `(11 12 12 20)`. On my machine the accompanying
report says we allocated 34 objects in a heap with 32 places. Four
objects went away in the middle of the computation. If those four
included the counter, we're in trouble.

We're going to build a model of memory inside Common Lisp. The reader
and compiler from Part IV still work. We'll change the representation
of the values that flow through the machine. We'll keep the previous
`vm` command so we can check our work.

Suppose we give the machine a vector and make it promise to
put every new pair into one of its positions. We can enforce
a limit now. We can also examine the vector when it's full.
How can we tell which positions we're allowed to reuse?

An obvious place to start is the result register. If it holds
a pair, we'd better keep that pair. If it holds the number 13,
we're quite free to reuse position 13 as far as that result is
concerned. Until now SBCL could tell us which kind of thing
we had by answering `consp`. As soon as we start using integers
for addresses we owe ourselves another way of answering that
question.

## An integer and a pair walk into a register

Give the machine a pair at index 13. Now have it add 6 to 7.
It has to be possible to hand either result to `car` and get
exactly one complaint.

Reserve the bottom two bits of an integer for a *tag*. Put the actual
information, the payload, above those bits.

| Low bits | Payload | Example | Encoded word |
| --- | --- | --- | ---: |
| 00 | signed integer | the integer 13 | 52 |
| 01 | heap index | a pair at 3 | 13 |
| 10 | heap index | a frame at 3 | 14 |
| 11 | heap index | a closure at 3 | 15 |

The last three rows are alternative uses of the same address. Only
one object can live there at a time. The number 13 in a register
now has a perfectly definite meaning. Try writing the three operations
before looking at [heap.lisp](../src/heap.lisp).

```lisp
(defun tagged (payload tag) (logior (ash payload 2) tag))
(defun tag-of (x) (when (integerp x) (logand x 3)))
(defun payload (x) (ash x -2))
```

Start `sbcl --load workbench.lisp` and enter `(in-package :building-lisps)`.
Try `(tagged -7 0)`, `(tag-of -28)` and `(payload -28)`. You should
get −28, 0 and −7. Arithmetic right shift is doing something useful
for us here. We also get arbitrary precision from the host. A fixed
width word would give us a new problem at the ends of the range.

Symbols, including `nil` and `t`, and host primitive functions keep
their host representations. A machine word in this book is a convention
for values, with no claim about the bit layout of an SBCL object.
The integer zero encodes to zero and remains true.

```lisp
(list (if 0 'yes 'no) (integerp 13) (integerp (cons 1 2))
      (atom (cons 1 2)) (atom nil))
; heap => (YES T NIL NIL T)
```

## The arithmetic lab

Take two encoded integers and add them, leaving the tags on. Decode
the result. Now multiply the same encoded integers and decode once.

With 6 and 7 you get `24 + 28 = 52`, which decodes to 13. But
`24 * 28 = 672`, which decodes to 168. We've multiplied the scale
factor by itself. More alarming, adding two words tagged 01 gives
you something tagged 10. We seem to have invented frame arithmetic.

Make a wrapper for a host arithmetic operation. Check every argument
for tag zero, decode the operands, run the operation and encode an
integer result. Preserve predicate results as symbols. Compare your
version with `numeric-primitive` in [words.lisp](../src/words.lisp).

```lisp
(list (* 6 7) (+ -7 49) (< -1 0) (= 13 (+ 6 7)))
; heap => (42 42 T T)
```

Try `(+ 1 (cons 6 7))`. An error here is progress.

## Where the payload points

Make an arena with room for three objects. The following is host code.

```lisp
(let* ((heap (make-heap 3))
       (tail (new-pair heap (integer-word 7) nil))
       (head (new-pair heap (integer-word 6) tail)))
  (list tail head (object-at heap tail) (object-at heap head)))
```

You should see `(1 5 #(1 28 NIL) #(1 24 1))`. Draw the two vectors.
The first field of each is a header identifying its layout. The last
1 in the second vector is a reference to slot zero. Having the kind
in the header as well as in the reference lets us check that the two
agree. This is handy when debugging a collector.

Our unit of capacity is one object. A frame with twelve variables
takes one position in the arena, just as a pair does. SBCL allocates
the backing vectors, code, symbols and machine bookkeeping. What we
control is which guest objects are allocated, which survive, and
which addresses refer to them.

```lisp
(let ((tail (list 7)))
  (let ((xs (cons 6 tail)))
    (list xs (eq tail (cdr xs)) (car (cdr xs)))))
; heap => ((6 7) T 7)
```

A printer could give us the right first answer even if we copied
the tail. It's the middle answer that asks whether we kept the
original object. We'll ask that question rather often.

[Next · Keeping one counter](22-counter.md)
