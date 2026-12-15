# 47. The missing message

Let's compute the sum of the squares of 6 and 7. I want to
split the work among three jobs, and I'd like the one doing
the addition to know as little as possible about the other
two. All it knows is that two numbers will arrive on a
channel called `squared`.

Here's its entire contribution. Look at it from the point
of view of the evaluator.

```lisp
(+ (receive 'squared) (receive 'squared))
```

While we're waiting for the second number, where is the first
one? Who can get at it? What would have to happen for us to
lose it?

Call the three jobs `source`, `square` and `sink`. The source
knows the numbers, the middle job knows how to square one,
and the sink does our addition. They all agree in advance
that there will be two numbers. Predict which job will
finish last.

```lisp
; task lab
(schedule
  (list
    (list 'source (lambda () (send 'raw 6) (send 'raw 7) 'sent))
    (list 'square (lambda ()
                    (let ((forward (lambda ()
                                     (let ((x (receive 'raw)))
                                       (send 'squared (* x x))))))
                      (forward) (forward) 'sent)))
    (list 'sink (lambda () (+ (receive 'squared) (receive 'squared))))))
```

In the offline book, leave **Source sends** at **6 and 7**.
Step until the sink is waiting for the second time. Each step
here is a whole turn of the scheduler. A single turn can take
many steps of the Chapter 36 machine.

For a paper copy, use the [recorder](../tools/task-trace.lisp)
and these two inputs. The columns give the task, the event,
its argument, the ready queue *after* the event and the
number of blocked tasks.

```sh
sbcl --script tools/task-trace.lisp < examples/pipeline.lisp
sbcl --script tools/task-trace.lisp < examples/stalled.lisp
```

## Find the 36

| Turn | What just happened | Ready, oldest first | Waiting |
| ---: | --- | --- | ---: |
| 0 | Installed the jobs | source, square, sink | 0 |
| 1 | Source offered 6 | square, sink | 1 |
| 2 | Square accepted it | sink, source, square | 0 |
| 3 | Sink asked for a square | source, square | 1 |
| 4 | Source offered 7 | square | 2 |
| 5 | Square delivered 36 | sink, square | 1 |
| 6 | Sink asked again | square | 2 |

At turn 5 the 36 is an argument in a closure on the ready
queue. Look at `wake` in [the scheduler](../lib/scheduling.lisp).
It bundled up the sink's resumption with the value to supply
when the sink next runs.

At turn 6 the 36 has moved. The evaluator finished the first
argument of `+`. The second `receive` suspended a computation
whose argument frame already contains 36. Follow the receiver
queue for `squared` to the saved segment. Somewhere in there
is the equivalent of `(+ 36 _)`. We didn't need a variable
for a running total in the program.

Step to turn 9. The sink and square are both runnable. The
sink gets 49, returns 85 and leaves square one last turn
to return `sent`. The task that calculated the last square
finishes *after* the task that used it.

Remember the 5 we found on the [operand stack](14-bytecode.md)
while we were doing a subtraction? The 36 has exactly the same job. It's the
completed first operand of a call whose second operand
is still being evaluated. The main difference is that
we can now point to the data structure holding it, put
that structure on a queue, and spend as long as we like
running unrelated programs.

That last freedom has a consequence we didn't have to
worry about when all we were waiting for was a subtraction.
The other program may have finished without giving us
what we need.

## Lose one message

Switch to **6 only** or open [the shorter source](../examples/stalled.lisp).
Compare the runs one turn at a time. When is the first
difference visible? At what point can the scheduler conclude
that no one can finish the job?

The histories diverge at turn 4. The source returns `sent`.
It has done everything its program asked of it. Even now the
sink can receive 36. At turn 7 square waits on `raw` while
the sink waits on `squared`. The ready queue is empty.
The result begins `(BLOCKED 2 ...)`.

We can get the same kind of failure with a much smaller
program. Try changing the order of the two calls.

```lisp
(schedule
  (list (list 'alone (lambda () (send 'x 42) (receive 'x)))))
; tasks => (BLOCKED 1 ((ALONE SEND X)))
```

Even though there's a perfectly good receiver in the text,
running it requires returning from the send.

## Lab · How many messages?

Remove the agreement about two numbers. Have the source send
the symbol `end` after its last integer. Let square forward
that symbol untouched and finish. Let the sink accumulate a
sum until it sees `end`. Write both loops as tail calls.
Use `eq` to recognize the symbol before doing arithmetic.

Run three trials. Send just `end`, then 6 followed by `end`,
then both numbers followed by `end`. Look for sink results
0, 36 and 85. Now omit the final `end`. Who is still waiting?
What should happen if we want to send symbols as ordinary data?

Try [the worked solution](../examples/end-marker.lisp) after
writing your own. Each trial returns the scheduler status, the
number of blocked tasks and the answer recorded by the sink.

```sh
sbcl --script run.lisp tasks < examples/end-marker.lisp
```

```text
((FINISHED 0 0) (FINISHED 0 36) (FINISHED 0 85) (BLOCKED 2 WAITING))
```

In that last trial the sink has already added 36 and 49.
Find the assignment that would let us see the sum. What has
to return before that assignment can happen?

## Back to Common Lisp

We've given a guest program quite a bit of authority over its
future. It can try the same choice several times, hand out one
answer at a time or wait until somebody else has a value for it.

Recall [the exhausted simplifier](13-simplifier.md). When it
runs out of budget, I'd like to inspect the expression it was
working on and perhaps give it ten more rewrites. Who should
decide? Can the caller make that decision while the simplifier's
bindings are still in place? Keep the timing of `perform` in
mind when we return to the direct interpreter. Watch what
happens when a condition handler simply returns.

[Next · What went wrong?](48-conditions.md)
