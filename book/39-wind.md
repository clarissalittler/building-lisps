# 39. What happens to the cleanup?

Suppose a function records when you enter it and when you leave.
You call it once. It finishes. Later you invoke a continuation
captured halfway through the function. How often should it record
your arrival?

In [this experiment](../examples/wind.lisp), read the three
arguments of `dynamic-wind` as instructions for arriving,
doing the work and leaving. We'll save a way back into the
middle of the work. If a jump counts as an arrival, the log
should contain two copies of `enter`. Try it on the CEK machine.

```lisp
; control lab wind
(let ((again nil) (log nil) (count 0))
  (let ((note (lambda (x) (setq log (cons x log)))))
    (dynamic-wind
      (lambda () (note 'enter))
      (lambda ()
        (note (call/cc (lambda (k) (setq again k) 'first))))
      (lambda () (note 'leave)))
    (setq count (+ count 1))
    (if (= count 1) (again 'second) log)))
; wind => (LEAVE SECOND ENTER LEAVE FIRST ENTER)
```

Read the log from right to left. We enter, record `first` and
leave. On the jump back we enter again, record `second` and leave
again. We run the before procedure twice even though we evaluated
the expression that *created* it just once.

We're implementing the entry and exit rules for
[Scheme's dynamic-wind](https://people.csail.mit.edu/jaffer/r5rs/Control-features.html)
in our single-value CEK machine. A *thunk* is a procedure of no
arguments. There are three of them here. The middle thunk supplies
the value of the whole call. Try giving the other two very
tempting results.

```lisp
(dynamic-wind (lambda () 100) (lambda () 42) (lambda () 200))
; wind => 42
```

In Chapter 19 we took a good deal of trouble to run a cleanup
on the way out of a computation. We never once had to consider
what to do on the way back in. Imagine that the code we're
about to resume expects a log file to be open and the cleanup
closed it. Jumping straight to the next instruction would be
a rather efficient way of writing to a closed file.

We need a pair of actions, one for crossing the boundary
in each direction. The tricky part is deciding which
boundaries a particular jump crosses. A jump from one place
inside the log-writing code to another place inside it
should leave the file alone.

## First do the ordinary call

Maintain a second list in the machine. `cek-winds` describes the
active dynamic extents, innermost first. Each element contains the
two procedures to run at the boundary.

1. Invoke the before thunk with an `:enter` frame waiting for it.
2. When that frame receives a value, ignore the value, push a
   fresh path node and invoke the body with `:depart` waiting.
3. On departure remove the node, then run its after thunk with
   `:restore` holding the body's answer.
4. Discard the after thunk's result and deliver the saved answer.

Check the order in [winders.lisp](../src/winders.lisp). The before
and after procedures run *outside* the extent they guard. In
the replay select **Leave** and step once. Watch the depth go
from one to zero before we execute the after procedure.

## Where do the paths meet?

Capture the wind list along with `k`. Invoking that continuation
might take us between two parts of the same enclosing computation.

```text
Current      B2 ──► B1 ──┐
                         ├──► A ──► NIL
Destination  C2 ──► C1 ──┘
```

Write the order of calls on paper. I get `after-B2`, `after-B1`,
`before-C1`, `before-C2`. We're still in A. Two invocations of
the same thunk can have the very same code and captured bindings.
We identify their extents by the identity of the path nodes.

Implement `cross-winds`. Start with the destination continuation.
Walk the longer path outward. On a tie advance the destination
first. Each time you drop a node from the destination, prepend
an `:arrive` frame holding that path. Each time you drop a
current node, count an exit. Stop when the two remaining lists
are `eq`. Finally prepend that many `:depart` frames.

Why are the arrivals already in the correct order? The first one
we saw was C2. Prepending C1 put it ahead of C2. The departures
will take their procedures from the current list in the order
we pop them.

## Follow the second entrance

In the HTML replay choose **Jump**. We're about to supply
`second` to a saved continuation. Step once. The next record
is `ARRIVE`. We still have depth zero. Invoke the before thunk
with an `:inside` record remembering both the destination path
and `second`. On completion reinstall that exact path and pass
`second` along. Now the original call to `note` can finish.

## Lab · Leave early

We've come back in through a saved continuation. Let's go
out through one. If we put the only call to the after
procedure in the code for an ordinary return from the body,
which entry will be missing from the log?

```lisp
(let ((log nil))
  (list (call/cc
          (lambda (out)
            (dynamic-wind
              (lambda () (setq log (cons 'in log)))
              (lambda () (out 42))
              (lambda () (setq log (cons 'out log))))))
        log))
; wind => (42 (OUT IN))
```

See [control-tests.lisp](../tests/control-tests.lisp) for a
jump between siblings under one shared parent. Draw the route.
Then try a jump to a continuation with the *same* path. How
many boundary procedures should run during the jump?

Our scope here is ordinary returns and guest continuation jumps.
Host errors stop the evaluator. We make no cleanup guarantee on
those errors, and the exercises avoid transfers into or out of
the hooks themselves. Chapter 12's Common Lisp `unwind-protect`
still has its original behavior.

[Next · Let a failure choose the next answer](40-search.md)
