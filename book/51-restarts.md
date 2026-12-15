# 51. An offer with a lifetime

Suppose I call a function written by somebody else. Deep
inside, it needs another number. I know which number I'd
like to give it. I haven't the foggiest idea where in its
implementation to put that number.

There are two directions of communication hiding here.
Suppose a reader gets to the end of a damaged file. The
reader is in a good position to say “I can use a value
in place of the missing number.” The program that called
it may be in a good position to say “For this particular
file, zero would be fine.”

We could give the reader a special argument for that case
and pass it down through every intermediate call. Instead
we'll let the reader advertise a procedure under a name for
as long as it's prepared to make the substitution. Code
running during that interval can look up the offer and
call it. The name is the part the two authors need to
agree on.

Common Lisp calls such an offer a *restart*. Let's take
the damaged file out of the experiment for a moment. We'll
offer a calculation named `supply-number` that adds two to
whatever number it gets. Try taking up the same offer twice
while it's available.

```lisp
(restart-bind ((supply-number (lambda (n) (+ n 2))))
  (list (restart-name (find-restart 'supply-number))
        (invoke-restart 'supply-number 40)
        (invoke-restart 'supply-number 10)))
; conditions => (SUPPLY-NUMBER 42 12)
```

There isn't a condition in sight. We can make a restart
available during any computation. Here the function returns
to the code that invoked it. We can ask it to do something
else a moment later.

## Find a particular offer

Implement [restart-bind](https://www.lispworks.com/documentation/HyperSpec/Body/m_rst_bi.htm)
with a second dynamic list in [restarts.lisp](../src/restarts.lisp).
Evaluate the functions before installing the new entries.
Give each entry a name and a function. Leave the third field,
`key`, empty for now.

The nearest entry of the requested name wins. Keep the
entry itself around as another way of designating a restart.

```lisp
(restart-bind ((supply-number (lambda (n) (+ n 2))))
  (let ((first (find-restart 'supply-number)))
    (restart-bind ((supply-number (lambda (n) (* n 2))))
      (list (invoke-restart 'supply-number 10)
            (invoke-restart first 10)
            (eq first (find-restart first))))))
; conditions => (20 12 T)
```

Try calling the same function twice. Its name is still
available after the first call. What about the repair it
offers?

```lisp
(flet ((run (n)
         (restart-bind ((repair (lambda () n)))
           (invoke-restart 'repair))))
  (list (run 1) (find-restart 'repair) (run 2)))
; conditions => (1 NIL 2)
```

A Common Lisp [restart has dynamic extent](https://www.lispworks.com/documentation/HyperSpec/Body/t_rst.htm).
Keep the name if you want to look it up later. Using a saved
restart object after its binding has ended is outside that
guarantee. Our [guest-only test](../tests/condition-tests.lisp)
deliberately tries this. We check the active list by identity
and reject the stale record even when a new offer has the
same name. Compare that with the escaped segment in Chapter 41.
We could still call that segment long after its original
`reset` had returned.

## Put the two lists to work

Here a handler knows how much to contribute. The function
that installed the restart knows how to use it. Watch where
`room` is bound.

```lisp
(define-condition more-room () ())
(handler-bind
    ((more-room (lambda (c)
                  (when (typep c 'more-room)
                    (invoke-restart 'increase 2)))))
  (let ((room 40))
    (restart-bind ((increase (lambda (n) (setq room (+ room n)))))
      (list (signal 'more-room) room))))
; conditions => (NIL 42)
```

The handler has no lexical access to `room`. The restart
function does. While the handler is running we have hidden
one group of handlers. Every restart is still there.

Follow the three returns. The [restart function](https://www.lispworks.com/documentation/HyperSpec/Body/f_invo_1.htm)
returns 42 to the handler. The handler returns 42 and
declines. Finally `signal` returns `nil`. Reading the cell
gives us 42.

## Lab · Make the repair decisive

Replace `signal` with `error` and give `more-room` the
parent `error`. Does increasing `room` get us past the call
to `error`? Run this with the guest interpreter.

Try putting a `block` around the whole `restart-bind`. Have
the restart function increase `room` and then `return-from`
that block with `room`. The restart has now picked a place
to continue. Why would putting the block around just the
call to `error` leave the function unable to name it?

In most of our examples the author of the repair knows that
destination in advance. Let's give them a syntax for saying
where it is.

[Next · Keep the work we've done](52-recovery.md)
