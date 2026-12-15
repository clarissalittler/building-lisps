# 38. Return again

How many times can a function call return? I suggest we answer
this empirically.

We'll interrupt the construction of a three-element list
right in the middle. On either side of the interruption we'll
add one to the same counter. If we can come back to the middle
again, will we get the old number on the left? Will we do the
increment on the right again? Keep the rows we finish so we
can tell those possibilities apart.

```lisp
; control lab rewind
(let ((n 0) (again nil) (log nil))
  (let ((row (list (setq n (+ n 1))
                   (call/cc (lambda (k) (setq again k) 10))
                   (setq n (+ n 1)))))
    (setq log (cons row log))
    (if (< n 4) (again (* n 10)) log)))
; cek => ((1 30 4) (1 20 3) (1 10 2))
```

In the HTML edition choose **Capture**. From the command line
you can get the same recording as a table.

```sh
sbcl --script tools/cek-trace.lisp n again log < examples/rewind.lisp
```

The [recorder](../tools/cek-trace.lisp) numbers the distinct
continuation lists it encounters. In this run the one we're
about to save is `K12`. Its next frame says `LIST (1) _`.
The underscore is where the next argument will go. The first
increment has happened. We already have its answer.

The next frame after that one says `lambda NIL _`. Where on
earth did we get a second lambda? Remember how we implemented
the `let` that binds `row`. We have a procedure waiting for
its first argument, which will be the finished row.

Make two columns on your paper. On the left write what
`list` has already received. On the right write the contents
of the variable `n`. At capture both columns have a 1 in
them. That's a rather unfortunate coincidence if you're
trying to figure out what's getting saved.

Suppose, instead, that the first operand had been
`(progn (setq n (+ n 1)) 99)`. Would you expect to see
99 once, three times, or somewhere in the arithmetic we
do on `n`? Keep the two columns separate as we go.

## Run it forwards

At step 41 we give 10 to `K12`. We now owe `list` one more
argument, so we increment `n` again, getting 2. We finish
constructing the row, bind it, push it onto `log` and decide
that 2 is less than 4.

Choose the first **Jump**. We're back at an empty continuation,
about to apply the saved `K12` to 20. Press **Step** once.
We've arrived at the same continuation as at step 41. Compare
the watched cells.

| Step | Value delivered to K12 | `n` before the final increment | Finished row |
| ---: | ---: | ---: | --- |
| 41 | 10 | 1 | `(1 10 2)` |
| 90 | 20 | 2 | `(1 20 3)` |
| 139 | 30 | 3 | `(1 30 4)` |

If you tried the variation with 99, you get it in the first
column of *every* row. The last column is still 2, 3 and 4
in the order in which we made the rows.

The first column of each row stays 1 because it was an *answer*
saved in a frame. The last column changes because the expression
that computes it consults a *binding*. We saved a reference to
that binding. Time travel would have been a rather unfortunate
implementation technique here. If we kept restoring `n` to 1 we'd
never get out of this program.

`call/cc` ran its receiver once. We supplied three answers to
the same waiting computation. A continuation that supports repeated
invocation is often called *multi-shot*.

## Wait until the evaluator has returned

Let's remove the guest loop. Try the following at the host prompt
after loading `workbench.lisp` and entering the book package.

```lisp
(defparameter *ticket*
  (third (cek (read-one
    "(let ((n 0))
       (list 6 7 (call/cc (lambda (k) k)) (setq n (+ n 1))))"))))
(resume-cek *ticket* 10)
(resume-cek *ticket* 20)
```

The receiver simply returns its argument. That put a continuation
in the third position of the original result. The original
increment made `n` equal to 1. The two later calls give us
`(6 7 10 2)` and `(6 7 20 3)`. Substitute `cps` and `resume-cps`
and repeat the experiment with a fresh ticket.

The saved computation extends to the end of that guest evaluation.
It doesn't include the host's call to `third` or your REPL.
`resume-cek` starts a fresh set of registers and installs the
saved computation there.

## Lab · A bug that needs a second trip

In a scratch copy, substitute `nreverse` for `reverse` in
`enter-args`. Look at the reversed prefix `(7 6)` hanging
off the saved argument frame in the ticket experiment. Draw
the pointers after the first complete argument list has been
destructively reversed. Try resuming twice.

Even if no code alters the frame record itself, a destructive
operation on something accessible *through* it can spoil a later
use. Restore `reverse`. Now explain why we went to some trouble
to avoid mutating that list and took equal trouble to make
`setq` mutate a binding.

[Next · What happens to the cleanup?](39-wind.md)
