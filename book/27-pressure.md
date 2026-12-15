# 27. Will it fit?

A program allocates 1,300 objects. I have room for 30. Will it run?

Open [pressure.lisp](../examples/pressure.lisp). We make a counter,
increment it, do a great deal of pointless work and increment it
again. The work has one purpose. It gives us plenty of opportunities
to lose the counter.

```sh
sbcl --script run.lisp heap sweep 30 < examples/pressure.lisp
sbcl --script run.lisp heap copy 30 < examples/pressure.lisp
```

Both runs give us 42. Try 29. Before increasing the size again, see
if you can account for *every one* of the objects in the diagnostic.

## The two sums

Here's a smaller version of the expensive part.

```lisp
(labels ((churn (depth)
           (if (= depth 0)
               (list 1 2 3)
               (progn (churn (- depth 1))
                      (churn (- depth 1))))))
  (churn 2))
; heap => (1 2 3)
```

Draw a tree of the calls. There are four leaves and three other
calls. We allocate seven frames and twelve pairs. At the first
leaf we only have three calls to `churn` in progress.

In the file we start at depth 8. There are 256 leaves and 511 calls
in all. Count the allocations over the **whole run**.

| Source | Objects |
| --- | ---: |
| Seven library definitions, each with a frame and a closure | 14 |
| One top-level frame and the closures for `up`, `see` and `churn` | 4 |
| Two calls to `up` and one to `see` | 3 |
| Calls to `churn` | 511 |
| Three pairs at each leaf | 768 |
| Total | 1,300 |

Now count objects **on the first path down the tree**. The library
keeps 14 objects. The top-level frame and its three closures bring
us to 18. There are nine active calls at depths 8 through 0. That's
27 live objects. The first call to `up` has already returned and we
can reclaim its frame. We need three positions at once to build the
list. Twenty-nine really is one short.

Try this modification on paper. Have the first recursive
call return its list to a `let`, make the second call, and
then put both answers in a pair. We've done very little to
the shape of the recursion. But now every leaf on the left
must stay alive while we visit the right. By the time we're
done we have a tree of answers to hand back.

In the actual program `progn` discards the left answer.
It may sit in the heap for quite a while afterward. The
important moment for the collector is when the last path
to it disappears. The important moment for the allocator
is when we finally get around to taking the space back.
The report lets us see both effects.

## Read a report

Repeat the copying run with the capacities below. The report goes
to standard error, so you can redirect the answer separately.

| Capacity | Collections | Reclaimed | Moved | Occupied at exit |
| ---: | ---: | ---: | ---: | ---: |
| 30 | 257 | 1,280 | 6,428 | 20 |
| 32 | 255 | 1,268 | 6,765 | 32 |
| 48 | 63 | 1,255 | 1,690 | 45 |
| 96 | 18 | 1,245 | 474 | 55 |

Pick any row. Add the last column to the reclaimed column. You
should get 1,300. A move doesn't create another guest object for
this accounting. One library closure can move hundreds of times.

How did we manage to move *more* objects with 32 positions than
with 30? We changed where the collections happen. The average
number of survivors per collection rose from about 25 to about
26.5. For a closer look, bind `*collection-observer*` at the host
prompt in the `building-lisps` package.

```lisp
(let ((histogram (make-array 33 :initial-element 0)))
  (let ((*collection-observer*
          (lambda (heap event from to)
            (declare (ignore from to))
            (when (eq event :end)
              (incf (aref histogram (arena-used heap)))))))
    (heap-file "examples/pressure.lisp"
               (new-heap-session :policy :copy :capacity 32)))
  (loop for count across histogram for live from 0
        when (plusp count) collect (list live count)))
```

Each entry gives the number of survivors and how many times you
saw that many. Multiply the two numbers in each entry, then add
the products. You just reconstructed the `moved` column. At capacity 32 the
largest group in my histogram was `(27 192)`. Compare that 27 with
the path down the tree that we counted by hand.

Run the same experiment with `:sweep`. You get the same histogram,
but `moved` stays zero. The sweeper still traces the live objects
and walks the arena. These counts alone can't tell us which
implementation is faster. And `occupied` includes everything that
has become garbage since the last collection. We leave the heap
as we found it at the end of execution.

## The return of the simplifier

So far we've made pressure by doing a little work many times.
There's another way to get into trouble. A single operation
can ask for more room than we have left, even when very little
is alive. Before you run these commands, look at the tree
`(+ (* 1 x) (* 2 3))`. How large a request would you expect
to see? Keep that estimate for the first run.

```sh
sbcl --script run.lisp heap sweep 128 < target/simplify.lisp
sbcl --script run.lisp heap sweep 160 < target/simplify.lisp
sbcl --script run.lisp heap copy 160 stress < target/simplify.lisp
```

At 128 we get `18 live of 128 slots, requested 111`. Where did
we ask for a list of length 111? Look in [the program](../target/simplify.lisp)
for the call to `with-rewrite-limit`. Its arguments include nearly
the entire body of `simplify`. We're importing a tree of 111 pairs
for the guest macro expander. We haven't called `simplify` yet.

You can check that count without running the compiler. In the
host REPL, read the first four forms and take apart the fourth
one, the definition of `simplify`.

```lisp
(with-open-file (in "target/simplify.lisp")
  (let* ((*read-eval* nil)
         (forms (loop repeat 4 collect (read in)))
         (call (fourth (fourth forms))))
    (labels ((pairs (x)
               (if (atom x) 0
                   (+ 1 (pairs (car x)) (pairs (cdr x))))))
      (list (car call) (reduce #'+ (cdr call) :key #'pairs)))))
```

You should see `(WITH-REWRITE-LIMIT 111)`. Why use `reduce` here
instead of just counting the pairs of `(cdr call)`? The expander
receives each argument separately. The list we use to transport
the arguments lives in the host.

At 160 we get the familiar answer.

```text
(((+ X 6) 2) (NIL EXHAUSTED) (X 2) 0)
```

The ordinary run allocated 405 objects and collected twice. The
stress run allocated the same 405 objects and collected 166 times.
A reservation can cover a whole tree. It's a good thing we remembered
that a collection can also happen in the middle of an escape.

```lisp
; preload target/simplify.lisp
(list (multiple-value-list (simplify '(+ 0 (* 1 x)) 1))
      (multiple-value-list (simplify '(+ 0 (* 1 x)) 2))
      *rewrites-left*)
; heap => ((NIL EXHAUSTED) (X 2) 0)
```

## One more experiment

Change the leaf in `pressure.lisp` to return `42` directly. Predict
the allocation count and the smallest usable capacity. Check your
prediction. Then try returning `'(1 2 3)` instead. Can the very same
literal be collected and imported again during one run? Compare
capacities 30 and 600 before reading on.

With 42 at the leaves I get 532 allocations. We saved all 768
pairs, and we can just squeeze into 27 positions. With the quoted
list I get **535** allocations at capacity 600 and **1,300** at
capacity 30. The larger heap never collects, so after the first
leaf the other 255 loads all hit the literal cache. In the tiny
heap each leaf's three pairs are gone before we need them again.
We changed the heap size and changed how many allocations the
program made. That would have surprised me when we started out.

There's one question I'd like to leave you with. The function `up`
has one free variable, `n`. What would the compiler have to do to
let it keep just that variable? Try it on the counter from Chapter
22. Keep both functions first. After two increments, `see` must
still report 42. Then drop `see` and collect. This time, can you
make its closure disappear?

Keep your drawing of the parent frame. Compare it later with the
[inspector's output](72-inspector.md). The inspector uses the machine
we just finished, so it should still show the extra reference.

[Next · A variable nobody reads](28-free.md)
