# 59. Who calls the next method?

Suppose we've written a perfectly good way to work out a
charge, ten times the quantity. Now somebody wants a surcharge
of two on whole numbers. I'd like to write down the two in
the new method and leave the ten in one place. If the basic
rate changes next week, I know which line to edit.

We already know how to put the integer method first. What
the integer method wants to know is what the charge *would
have been* if we'd never installed it.

```lisp
(defmethod charge ((n number)) (* n 10))
(defmethod charge ((n integer))
  (if (next-method-p) (+ 2 (call-next-method)) 0))
(charge 4)
; clos => 42
```

How does the body of the second method get hold of the
first one? Searching for `charge` again with 4 would land
us right back where we started.

Write the answer to the dispatch question on paper.

```text
charge on 4       integer method, number method
```

Now cover the first entry with your thumb. What's left
is precisely the dispatch information the integer method
needs in order to make its call. The number method will
get the same treatment, only there's nothing left under
it. So `next-method-p` has a particularly inexpensive
implementation.

The nice thing about the thumb is that you can lift it.
Calling the next method needn't permanently remove anything
from the list. If a method asks twice, we'd like it to
start at the same place both times.

## Give the method its tail

In [combination.lisp](../src/combination.lisp) start with
`run-primary`. Give the most specific method a procedure
that knows how to run the remaining methods. If the tail
is empty, give it `nil`. Yes, we're back to passing around
a representation of what comes next.

In `run-guest-method` copy the procedure and its scope
header for this invocation. Extend the function environment
with two local functions. `next-method-p` asks whether we
have a successor. `call-next-method` invokes it. The
original method definition can be shared by arbitrarily
many active calls.

```lisp
(defmethod echo-number ((x number)) x)
(defmethod echo-number ((x integer))
  (setq x 90)
  (list (call-next-method) (call-next-method 8) x))
(echo-number 7)
; clos => (7 8 90)
```

The procedure remembers the arguments on entry. Changing
the binding of `x` leaves those arguments alone. With an
explicit replacement we have to [check the ordered set of
applicable methods](https://www.lispworks.com/documentation/HyperSpec/Body/f_call_n.htm).
Try replacing 8 with a symbol in our interpreter. It would
change the method list, so we reject the call.

## Add the other methods

Cover the expected result below. Draw a line for the call
to `work`. Above it, put the methods that run on the way
in. Below it, put the methods that run on the way out.

```lisp
(defparameter *events* nil)
(defun note-event (e) (setq *events* (cons e *events*)))

(defmethod work :around ((n integer))
  (note-event 'enter)
  (let ((result (call-next-method)))
    (note-event 'leave)
    result))

(defmethod work :before ((n number)) (note-event 'broad-in))
(defmethod work :before ((n integer)) (note-event 'narrow-in))
(defmethod work ((n number)) (note-event 'base) (* 10 n))
(defmethod work ((n integer)) (note-event 'main) (+ 2 (call-next-method)))
(defmethod work :after ((n number)) (note-event 'broad-out))
(defmethod work :after ((n integer)) (note-event 'narrow-out))

(list (work 4) *events*)
; clos => (42 (LEAVE NARROW-OUT BROAD-OUT BASE MAIN BROAD-IN NARROW-IN ENTER))
```

Read the log from right to left. [Standard method combination](https://www.lispworks.com/documentation/HyperSpec/Body/07_ffb.htm)
gives us two different ways of getting to the next method.

* The `:around` methods and the primary methods make the
  decision themselves. An around method can decline to call
  the rest of the computation at all.
* Inside the around methods, the dispatcher calls all the
  `:before` methods, most specific first. On normal return
  from the primary computation it calls the `:after`
  methods, least specific first.

The oldest trick in the book would be to put the after
methods in an `unwind-protect`. Try a primary method that
throws to an enclosing catch. The after methods should
never run in that case. Use `multiple-value-prog1` in the
host to preserve the primary results across the after calls.

```lisp
(defmethod split-answer ((n integer)) (values n (+ n 1)))
(defmethod split-answer :after ((n integer)) 'ignored)
(multiple-value-list (split-answer 20))
; clos => (20 21)
```

## Lab · Move the observation point

Add an around method on `number` that records its own
entry and exit. Which of the original eight events fall
between them? Now make the integer around method return
immediately for negative numbers. Reset `*events*` and
try `(work -1)`.

Finally, ask what would happen if the first around method
called its successor twice. How many times would we run
`broad-out`? Count the events before looking at the log.

[Next · Add a method while the program runs](60-cache.md)
