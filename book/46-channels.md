# 46. Waiting for someone

Suppose I want to send you a number. I could store it in a
cell and let you check every time it's your turn. What do I do
when I'm ready to send you another number? How do I find out
whether you've read the first one?

Let's agree that my call to `send` can return as soon as
somebody has accepted the value. If I get there first, I can
sit out a few turns. You can do the same if you get there first.
This agreement is called a *rendezvous*.

## Make a partner

First give a running job the ability to introduce a new job.

```lisp
(schedule
  (list (list 'a (lambda () (spawn 'c (lambda () 3)) 1))
        (list 'b (lambda () 2))))
; tasks => (FINISHED 0 ((A SPAWN C) (B DONE 2) (C DONE 3) (A DONE 1)))
```

In `process` handle a `spawn` request by calling `start` on
the child and then `wake` on the parent with `nil`. This
puts the child ahead of its parent. Anyone already waiting
in the ready queue, including `b`, keeps their place.

A child can use the same lexical cells as its parent. Here's
a different way for them to communicate.

```lisp
(schedule
  (list
    (list 'parent
      (lambda ()
        (spawn 'child (lambda () (send 'answer 42)))
        (receive 'answer)))))
; tasks => (FINISHED 0 ((PARENT SPAWN CHILD) (CHILD SEND ANSWER) (PARENT MATCH (ANSWER CHILD)) (CHILD DONE NIL) (PARENT DONE 42)))
```

`CHILD SEND ANSWER` tells us the child had to wait.
`PARENT MATCH (ANSWER CHILD)` tells us who found whom.
Neither call has returned yet. The scheduler has two jobs
to put back on the queue. Which one should go first?

Yesterday every job that gave up its turn was willing to
run again immediately. A receiver waiting for a value is
different. We could keep putting it at the end of the ready
queue, taking it off, finding that we still had nothing for
it and putting it back. Given two receivers and no senders
we'd have an impressively busy machine.

Let's take the receiver out of circulation. We have to
leave it somewhere a sender can find it. Since the sender
knows the name of the channel, that's a good name under
which to file the suspended computation. If the sender
gets there first we'll have to file both a computation
and the value it wants to deliver.

## Two queues per channel

Use a symbol to name a channel. Give each invocation of
`schedule` a fresh association list. Each entry maps a name
to a pair of queues. One holds waiting senders and the other
holds waiting receivers. Compare names with `eq`.

Store `(name resume value)` in a wait queue. A sender brings
a value. For a receiver we leave `nil` in that position.
Write `exchange` in [scheduling.lisp](../lib/scheduling.lisp)
by filling in this table first.

| Arriving | Other queue empty | Other queue has a peer |
| --- | --- | --- |
| Sender with `x` | Save the sender | Wake receiver with `x`, then sender with `nil` |
| Receiver | Save the receiver | Wake sender with `nil`, then receiver with sender's value |

Each save adds one to `waiting`. Each match subtracts one.
The arriving task was running a moment ago, so it hasn't been
counted. In both cases the older partner gets the earlier
place at the back of the ready queue. Nobody runs inside
`exchange`.

Why can't both wait queues on a given channel be nonempty
at the end of a turn? Check that your answer still works if
the message is `nil`.

```lisp
(schedule
  (list (list 'a (lambda () (send 'x nil)))
        (list 'b (lambda () (send 'x 2)))
        (list 'c (lambda () (list (receive 'x) (receive 'x))))))
; tasks => (FINISHED 0 ((A SEND X) (B SEND X) (C MATCH (X A)) (A DONE NIL) (C MATCH (X B)) (B DONE NIL) (C DONE (NIL 2))))
```

The first take finds a record even though its payload is
`nil`. If you test the payload for truth you'll lose a task.
Try the [case with two receivers waiting](../tests/effect-tests.lisp)
and trace the other row of the table.

## An empty ready queue

Before we had channels, the scheduler could go home as soon
as it ran out of ready jobs. Try applying that rule to the
following two jobs. By the time the queue is empty, how
many of the jobs have actually returned?

```lisp
(schedule
  (list (list 'a (lambda () (send 'x 1)))
        (list 'b (lambda () (receive 'y)))))
; tasks => (BLOCKED 2 ((A SEND X) (B RECEIVE Y)))
```

There is a sender. There is a receiver. Unfortunately we
disagree about the name of the channel. We have no outside
source of events and no runnable job left to remedy the
situation. Return `blocked` with the count and the history.
Once we return this report the caller has no handle on the
wait queues.

## Lab · Change the policy

In the parent and child example, arrange to wake the parent
before starting the child. Predict the entire history before
running the modified scheduler. Who waits, who reports a
match and who finishes first? Check whether the parent still
receives 42.

Then put the original order back and wrap the child's `send`
in a `dynamic-wind` that logs entry and exit in a shared list.
At the instant the parent finds a waiting child, is the
child's wind active? Use Chapter 44 to explain the log.

[Next · The missing message](47-pipeline.md)
