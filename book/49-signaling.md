# 49. Who wants to know?

Here's an experiment to try before implementing `signal`.
Make a prediction about each of the three elements of the
answer.

```lisp
(define-condition pulse () ())
(let ((count 0))
  (handler-bind ((pulse (lambda (c)
                          (when (typep c 'pulse)
                            (setq count (+ count 1)))
                          42)))
    (list (signal 'pulse) (signal 'pulse) count)))
; conditions => (NIL NIL 2)
```

Where did the two 42s go? The [rule for signaling](https://www.lispworks.com/documentation/HyperSpec/Body/f_signal.htm)
gives a very particular meaning to the ordinary return of a
handler. It *declines*. The search goes on. If we reach the end
of the search, `signal` returns `nil`.

This gives us a useful way to observe a program. Install a
handler that records the conditions we're interested in and
then returns. The next handler still gets its chance.

Imagine installing that counter around a program written by
somebody else. The author has already arranged for a handler
to ring a bell on each pulse. Do you expect the bell to stop
ringing the day you add the counter? Neither do I. It would
be especially odd if the answer depended on the value of the
last expression in our counting function.

Compare this with our `ask` handler in Chapter 42. There the
body was waiting for somebody to supply a price. Here the
signaler already knows how to proceed if nobody intervenes.
That difference is going to save us the considerable trouble
of cutting out a piece of the continuation every time anybody
wants to ring a bell.

## Install a group

In [the evaluator](../src/interpreter.lisp), arrange for
`handler-bind` to receive unevaluated arguments. In
[eval-handler-bind](../src/conditions.lisp) evaluate the
expressions that produce the handlers in the surrounding
environment. Pair each resulting function with the type name
beside it. Keep the pairs in source order.

Put this whole group at the front of a dynamically bound
list. One `handler-bind` contributes one group. Evaluate its
body with that longer list. On the way out, restoring the
old binding takes the group away, even on a nonlocal exit.

```lisp
(define-condition bell () ())
(let ((log nil))
  (flet ((note (tag)
           (lambda (c)
             (when (typep c 'bell)
               (setq log (cons tag log))))))
    (handler-bind ((bell (note 'outside)))
      (handler-bind ((bell (note 'first))
                     (bell (note 'second)))
        (signal 'bell))))
  log)
; conditions => (OUTSIDE SECOND FIRST)
```

We put each new event at the front of `log`. Read the result
from right to left. The inner group gets the first chance, in
the order we wrote it. Then we try the older group.

## Signal from a handler

What would go wrong if we simply walked all those pairs and
called each matching function?

```lisp
(define-condition knock () ())
(define-condition reply () ())
(let ((log nil))
  (handler-bind
      ((reply (lambda (c)
                (when (typep c 'reply)
                  (setq log (cons 'outside log))))))
    (handler-bind
        ((knock (lambda (c) (when (typep c 'knock) (signal 'reply))))
         (reply (lambda (c) (when (typep c 'reply)
                              (setq log (cons 'inside log))))))
      (signal 'knock)))
  log)
; conditions => (OUTSIDE)
```

While the `knock` handler is working, the entire group it
belongs to is unavailable. A nested signal starts with the
next outer group. An earlier group that we've already passed
in the search is also unavailable. That's why we kept the
group boundaries.

In `notify-guest` draw a line just after the group we're
trying. Bind `*guest-handlers*` to the portion below that
line around the call to `invoke`. Our original loop still
has its own cursor. When the handler returns we can go right
on trying its siblings. See the [handler binding rules](https://www.lispworks.com/documentation/HyperSpec/Body/m_handle.htm).

## Lab · Keep the object

```lisp
(define-condition chime () ())
(let ((original (make-condition 'chime)) (seen nil))
  (handler-bind ((chime (lambda (c) (setq seen c))))
    (signal original))
  (eq seen original))
; conditions => T
```

Implement both entry points in `as-notice`. When the caller
supplies a class name, construct an instance. When the caller
has already made the condition, pass it along unchanged.

Now replace `signal` with `error` in the very first experiment.
Use the guest `cl` command for this trial. The count changes
once and the computation stops before it can build the list.
When all handlers decline, [error](https://www.lispworks.com/documentation/HyperSpec/Body/f_error.htm)
must seek help. We'll get to the debugger in Chapter 53. First
let's write a handler that can get us out of trouble.

[Next · Before and after cleanup](50-handling.md)
