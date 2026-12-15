# 33. A hundred thousand handoffs

A compiler could do very well on our countdown by spotting
a call to the procedure it's compiling and jumping back to
the beginning. How would we catch it taking that shortcut?

Let's put two procedures in the race and pass the remaining
distance from one to the other. Give them 24 places on the
heap for the whole [relay](../examples/relay.lisp). Run the
ordinary machine first, then the one with our compiler passes.

```sh
sbcl --script run.lisp heap copy 24 < examples/relay.lisp
sbcl --script run.lisp opt copy 24 < examples/relay.lisp
```

The first machine runs out of space with all 24 positions live.
The second answers `(RIGHT 0)`. Open the file and find the recursive
call in which a function invokes itself.

There isn't one. The two procedures pass a number back and forth.
One uses `funcall` and the other uses `apply`. Here is a shorter
version you can run on every machine.

```lisp
(labels ((left-step (n)
           (if (= n 0)
               (values 'left n)
               (funcall #'right-step (- n 1))))
         (right-step (n)
           (if (= n 0)
               (values 'right n)
               (apply #'left-step (list (- n 1))))))
  (multiple-value-list (left-step 9)))
; opt => (RIGHT 0)
```

The outer call has a `COLLECT` waiting for it. We want both
answers assembled into a list. Inside the relay, either function
can give its continuation to the other. Follow the `:funcall` and
`:apply` cases through [heap-call](../src/heap-vm.lisp). We can
change the callee and rearrange the arguments several times before
we know whether we have a primitive or guest code. Keep the
decision about the continuation through that entire loop.

Take two consecutive handoffs. `left-step` has an `n` and
computes a smaller one for `right-step`. Before the new call
we need both the old invocation and enough information to
start the new one. Once we're inside `right-step`, what could
make us look up the old `n` again? Neither function closes
over the other one's parameter. And there is no pending
addition that might want it on return.

That's why the interesting number is the largest amount of
work we have to keep *at once*. We can go right on making
new frames, making lists for `apply` and throwing them away
for a very long time. A counter of allocations will keep
going up quite happily on a machine with a fixed space bound.

## Account for the peak

The longer program makes 100,001 handoffs. In the host workbench
try this from the repository root.

```lisp
(load "tools/probes.lisp")
(let ((text (with-open-file (in "examples/relay.lisp")
              (with-output-to-string (out)
                (loop for c = (read-char in nil) while c do (write-char c out))))))
  (probe text :tail :capacity 8))
```

`probe` runs a single chunk without loading the library. It returns
a property list of measurements and a list of results. Predict
`:peak` and `:tail` separately.

There's one ordinary return record for the outer call and one
implicit block for whichever function is currently running.
That's a peak of **two**. Every handoff executes `TAIL`. At the
base case there's one more `TAIL`, for the primitive `values`.
That makes 100,002. We count executed instructions, including
ones that immediately produce a value.

A bounded control stack is entirely compatible with allocating
150,000 objects. Think about the single-element lists we're making
for `apply`. Now change the result of the relay so it retains a
list of every number it has seen. Would you expect it to fit in
eight positions?

## Compare like with like

The relay tells us that the changes taken together were
enough. It leaves us with a small accounting problem.
Which change got rid of a closure? Which one let us forget
a caller? We've kept a small program for each question.
Read down the column for allocations first. Then do the
same for the peak depth of the control stack. Do the two
numbers start to fall at the same point?

```sh
sbcl --script tools/compare.lisp examples/keep-up.lisp examples/direct.lisp examples/tail-lab.lisp examples/pending.lisp
```

Each row adds one pass to the previous row. `BASE` uses linked
frames. `FLAT` adds closure conversion. `DIRECT` adds the escape
analysis. `TAIL` adds the tail pass. The probe forces one final
collection after discarding the finished activation. `LIVE` counts
the objects reachable from the results and the session then.

| Question | Earlier | Later |
| --- | ---: | ---: |
| Keeping only `up`, how many objects survive? | 3 | 2 |
| Calling `bump` twice, how many closures do we make? | 1 | 0 |
| Counting down from eight, how many control records at peak? | 18 | 1 |
| With eight pending additions, how many at peak? | 18 | 17 |

The [pressure program](../examples/pressure.lisp) is a useful
counterexample to an optimistic reading of that table. Run it
through the same tool. The first recursive call to `churn` still
has a second one to make. That leftmost path down the tree sets
the peak. It's 18 both before and after the tail pass.

## Give it the whole language again

```sh
sbcl --script run.lisp heap copy 160 < target/simplify.lisp
sbcl --script run.lisp opt copy 160 < target/simplify.lisp
sbcl --script run.lisp opt sweep 160 stress < target/simplify.lisp
```

With ordinary collections the copying machine goes from 405
allocations to 414. It copies 29 objects in place of 36, counting
across both collections. These file runs include library startup
and expansion. We've changed several things at once. Neither
count measures elapsed time.

```lisp
; preload target/simplify.lisp
(defun try-again (tree)
  (let ((*rewrites-left* 50))
    (list (multiple-value-list (simplify tree 1))
          (multiple-value-list (simplify tree 2))
          *rewrites-left*)))
(try-again '(+ 0 (* 1 x)))
; opt => ((NIL EXHAUSTED) (X 2) 50)
```

## Lab · Substitute your compiler pass

Write `my-convert` in `work/my.lisp`. To start with, use the
reference code for the second pass and your own Chapter 28 walk.

```lisp
(defun my-convert (code mode)
  (my-find-captures code)
  (lower-chunk code nil mode))
```

In the workbench run `(reload)` and
`(practice-conversion #'my-convert 28)`. Omit the chapter number
to run all the Part VI examples. The workbench supplies the
compiler front end, VM and copying collector and asks for the
complete `:tail` mode. A reference run uses
`(practice-conversion #'convert-chunk)`. Check your decisions as
well as the answers, following [the tests](../tests/conversion-tests.lisp).

I'd like to end with the eight pending additions. We have eight
copies of almost the same unfinished computation. Can you write
a version of `walk` that carries one extra integer instead? Now
try the same trick on the simplifier. When we've finished the
left subtree, what, exactly, do we still have to remember about
the right one?

For the next experiment, keep the tree and the budget. We can
leave the optimized VM here. First we'll write down the pending work
of the walker in host Lisp. Then we'll return to the small evaluator
from [Chapter 3](03-closures.md) and do the same thing to every call.

[Next · While we're away on the left](34-walk.md)
