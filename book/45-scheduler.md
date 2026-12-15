# 45. Whose turn is it?

In the last chapter we took three answers from a search by
writing three calls to `next`. Imagine having a hundred such
searches going. We'd need to remember which ones were still
running and decide which one to ask next. We can write a
perfectly serviceable scheduler if we're willing to let each
search decide when it's somebody else's turn.

Start with two jobs. Cover up the last line and write the
five events in the order in which you expect to see them.

```lisp
(schedule
  (list (list 'a (lambda () (yield 1) (yield 2) 3))
        (list 'b (lambda () (yield 10) 20))))
; tasks => (FINISHED 0 ((A YIELD 1) (B YIELD 10) (A YIELD 2) (B DONE 20) (A DONE 3)))
```

The first two fields of the report say all the jobs finished
and nobody is waiting for help. The last field is the history.
Read the entries for `a` alone. Can you tell from them whether
there was another job?

Run the first three events with two index cards. Write
“start A” on one and “start B” on the other. Pick up A.
When it yields 1, cross out “start” and write “resume just
after the first yield.” Where you put the card down determines
the scheduling policy.

Put it on top of B and A can get straight back to work. Put
it underneath B and B gets a turn. We'll use the second
policy. It requires no change at all in the representation
of a suspended job. We can change our minds about fairness
by changing what we do with a list.

## Build the ready queue

We need to remove the oldest entry and put a new entry at
the end. If we use `append` every time we put a job back,
we'll copy the list of everybody else on every turn.

Use two stacks of index cards. Call one `front` and the other
`back`. Add new arrivals to the *top* of `back`. Take jobs
off the top of `front`. When you need a job and `front` is
empty, move the cards from `back` to `front` one at a time. Try this by hand.

```lisp
(let ((q (fifo)))
  (q 'put 'a)
  (q 'put 'b)
  (let ((first (q 'take nil)))
    (q 'put 'c)
    (list first (q 'view nil) (q 'take nil) (q 'take nil))))
; tasks => (A (B C) B C)
```

If you ever move `c` ahead of `b`, check *when* you reversed
`back`. Each entry moves from one list to the other at most
once. Over a sequence of puts and takes this gives us constant
amortized cost per operation. Asking for a `view` costs time
proportional to the queue length. We use it for tracing.

Write your version as a closure over two cells before looking
at [queues.lisp](../lib/queues.lisp). An empty take returns
`nil`. We'll always store a nonempty record in the ready queue.

## What can the scheduler put back?

A new job consists of a name and a procedure of no arguments.
When a running job yields we get a resumption of *one*
argument. We'd like the same dispatch code to run both.

First try the protocol without the queue. The definition of
`yield` is `(lambda (x) (perform 'task (list 'yield x)))`.

```lisp
(let ((reply
        (handle 'task
          (lambda () (list (yield 7) 42))
          (lambda (request k) (list 'pause request k))
          (lambda (value) (list 'done value)))))
  (let ((k (car (cdr (cdr reply)))))
    (let ((again (lambda () (k nil))))
      (list (car (cdr reply)) (again)))))
; tasks => ((YIELD 7) (DONE (NIL 42)))
```

There's our second kind of job. Package `again` with the
name and put it on the queue. The 7 is for the history. The
value that comes back to the yielding procedure is `nil`.
The saved segment already includes the handler that will
package the eventual result as `(done value)`.

Now implement just `start`, `wake`, `process` and `dispatch`
from [scheduling.lisp](../lib/scheduling.lisp), leaving out
everything except `yield` and normal completion. A turn takes
one entry, calls its procedure, processes the reply and makes
a tail call to `dispatch`. **Enqueue** the resumption. Calling
it immediately would give this job the next turn too.

```sh
sbcl --script tools/task-trace.lisp < examples/round-robin.lisp
```

Read the fourth column after each turn. I get `(B A)`,
`(A B)`, `(B A)`, `(A)` and `NIL`. The initial `START` row
shows the queue before anyone runs.

## Lab · How cooperative?

I've left two jobs ready to run. One changes a shared variable
twice. The other would very much like to catch it between
changes. Where in the first job could the scheduler possibly
get control?

```lisp
(let ((n 0))
  (schedule
    (list (list 'a (lambda () (setq n 1) (setq n 2)))
          (list 'b (lambda () n)))))
; tasks => (FINISHED 0 ((A DONE 2) (B DONE 2)))
```

Insert `(yield n)` between the two assignments and predict
what `b` will see. A task that loops forever without yielding,
making another request or returning can monopolize the machine.

The [depth experiment](../tests/effect-tests.lisp) compares
a job that yields ten times with one that yields ten thousand
times. Both reach the same maximum continuation depth. Find
the list whose length *does* grow with every turn. How would
you keep just the last ten events?

[Next · Waiting for someone](46-channels.md)
