# 41. How much of the rest?

In Chapter 40 I wanted to run part of a search today and the
rest tomorrow. I'll settle for a smaller convenience first.
I'd like the search to hand me an answer, let me do something
with it, and then give me another answer *when I ask*.

Here's a problem with using `call/cc` for that job. I can call
a saved continuation, but what happens to the computation that
was waiting for the call to return?

```lisp
(+ 100 (* 2 (call/cc (lambda (k) (+ (k 3) (k 4))))))
; effects => 106
```

The first invocation throws away the addition inside the lambda.
Nobody gets around to calling `k` with 4. Let's give ourselves
a way to capture just the multiplication.

```lisp
; control lab split
(+ 100
   (reset
     (lambda ()
       (* 2 (shift (lambda (k) (+ (k 3) (k 4))))))))
; effects => 114
```

```sh
sbcl --script run.lisp effects < examples/split.lisp
sbcl --script tools/cek-trace.lisp --effects k < examples/split.lisp
```

The new `effects` command uses the CEK machine from Chapter 36
with a larger initial environment. We've made `reset` and `shift`
ordinary procedures. `reset` takes a thunk, so the machine can
install a boundary before starting the computation. `shift` takes
a function expecting a single argument, the captured part.
Compare our spelling with the [reduction rules for shift and reset](https://docs.racket-lang.org/reference/cont.html).
Our language requires an explicit enclosing reset.

Try replacing `k` by an ordinary doubling function in the
second program. We call it on 3 and get 6. We keep the 6
while we call it on 4 and get 8. That gives 14. Only now
do we use the 100. The calculation takes very little effort
to follow precisely because we know what a function call
does when it's finished.

Our new operation has to recover that familiar behavior from
a piece of *unfinished* computation. We'll need to remember
where the doubling ends, and we'll need to supply a different
answer to “where do I go next?” on each of its two uses.
The first time we still have to do the second doubling. The
second time we have an addition waiting.

## Make the cut

Think of `reset` as putting a bookmark in the list of waiting
frames. We'll call it a *prompt*. Select **Shift** in the
recording. Just before step 22 the next frames, in order, are

```text
multiply by 2  /  RESET  /  add 100
```

Walk from the front to the first reset. Save the multiplication
and a copy of the marker as a callable *segment*. Leave the
receiver of `shift` working inside the original reset, with the
addition of 100 still outside. The multiplication is gone from
the running computation. Try ignoring the segment entirely.

```lisp
(+ 100 (reset (lambda () (* 2 (shift (lambda (k) 7))))))
; effects => 107
```

Now choose the first **Resume** and step once. We're giving 3
to a stack that begins with the saved frames and ends with the
current caller's frames.

```text
multiply by 2  /  RESET  /  begin adding  /  RESET  /  add 100
```

The multiplication produces 6. Returning through the first prompt
delivers 6 to the addition in the receiver. At the second resume
an 8 joins that 6. Only after we have 14 do we add 100.

## Build it

In [effects.lisp](../src/effects.lisp), begin with `cut-segment`.
For now assume there are no winders and `name` is `nil`. Push
records onto a fresh list while walking the original stack.
On finding the prompt, reverse your accumulated list and keep
the original tail starting at the prompt. Signal an error if
you run out of frames.

A segment invocation has the following central operation.

```lisp
(append (segment-frames part) k)
```

Here `k` is the continuation of the *invocation*. Chapter 37
simply replaced it with the saved continuation. Appending lets
the caller get an answer. We copy the spine of the saved list
and share the frame records. This costs time proportional to
the number of captured frames each time we invoke the segment.

## Lab · Why save the marker?

We saved a piece of a computation by cutting it off at a
marker. It seems wasteful to put a fresh marker around that
piece every time we use it. Here's how to find out what the
extra marker buys us. Arrange for the saved computation to
do a second `shift`. Which addition is it allowed to discard?

```lisp
(reset
  (lambda ()
    (shift (lambda (k) (+ 5 (k 0))))
    (shift (lambda (j) 7))))
; effects => 12
```

The first resume reaches the second `shift`. With the marker
reinstalled, the second shift discards work only as far as
that marker. The addition of 5 survives. Omit the marker from
the copy and work out who gets 7 instead.

Finally, let a segment outlive the reset that created it.

```lisp
(let ((twice (reset (lambda () (* 2 (shift (lambda (k) k)))))))
  (list (twice 3) (twice 4)))
; effects => (6 8)
```

A boundary gives us a way to specify which work belongs to
the computation we're saving. Next we'll give boundaries names.

[Next · Who answers this request?](42-handlers.md)
