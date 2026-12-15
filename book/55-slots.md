# 55. A place for a value

I want a numbered ticket. Each time I ask for one, I want
the next number. Occasionally I'll supply the number myself.
Does that use up a number?

We ran into much the same question at the ticket office in
Chapter 7. There a default could see the earlier arguments
of a call. Here the counter belongs to the person who *defined*
the class. Watch for the distance between the place we first
meet `counter` and the place where we finally need to add one.

```lisp
(let ((counter 0))
  (defclass ticket ()
    ((serial :initarg :number :reader ticket-number
             :initform (setq counter (+ 1 counter))))))
(list (ticket-number (make-instance 'ticket))
      (ticket-number (make-instance 'ticket :number 40))
      (ticket-number (make-instance 'ticket)))
; clos => (1 40 2)
```

The `let` has finished by the time we make the first ticket.
We'd be in trouble if we'd just saved the expression. We'd
also be in trouble if we'd evaluated it once at `defclass` time.
We already have exactly the representation we need for a
[captured initialization form](https://www.lispworks.com/documentation/HyperSpec/Body/07_ea.htm).

Draw one box for `counter` and a new box for the serial
number of each ticket. Making an ordinary ticket reads
and changes the first box and copies the answer into the
new one. Making a ticket with an explicit number writes
straight into its own box. There's no occasion even to
look at the counter.

This is a surprisingly good test of an implementation
of default values. A table of values computed at class
definition time would give every ordinary ticket the
same number. Calling the initializer on every allocation
and then overwriting the answer would leave gaps in the
numbering. Our test can catch both mistakes.

## Make a thunk

Find `parse-field` in [classes.lisp](../src/classes.lisp).
For each `:initform` make a guest procedure of no arguments.
Save the *definition's* lexical environment in that procedure.
Each invocation sees the same cell for `counter`.

At allocation time make a fresh association for every slot
in the class's effective slot list. Put the private unbound
marker in every cell. During initialization, look for the
first supplied argument whose keyword belongs to the slot.
If you find one, install the value. Otherwise, if the cell is
still unbound and there's a default procedure, invoke it.

```lisp
(defclass envelope ()
  ((address :initarg :to :accessor destination)))
(let ((e (make-instance 'envelope)))
  (list (slot-boundp e 'address)
        (setf (destination e) nil)
        (slot-boundp e 'address)
        (slot-value e 'address)
        (slot-boundp (slot-makunbound e 'address) 'address)))
; clos => (NIL NIL T NIL NIL)
```

Cover the two occurrences of `slot-boundp` after the
assignment and ask what the fourth answer alone tells you.
Now remove the assignment. What will happen when we try to
read the address?

## Two ways to write

An `:accessor` requests two methods. One reads the slot.
The other takes the new value and the object, in that order.
We store the latter under the compound name `(setf destination)`.
There are two slot places. [Part XI's assignment code](../src/places.lisp)
now handles both of them. Here's a test for both.

```lisp
(defclass gauge () ((n :accessor reading)))
(let ((g (make-instance 'gauge)) (visits 0))
  (setf (reading (progn (setq visits (+ visits 1)) g))
        (+ 40 visits))
  (setf (slot-value g 'n) (+ 1 (reading g)))
  (list visits (reading g)))
; clos => (1 42)
```

Draw the order of evaluation. We have to save the object
before evaluating the new value, even though we'll pass
the new value first. Generalizing this little trick to
user-defined places is a good reason to come back to
macros in Part XI.

## Lab · Initialization is a call

Our bootstrap installs a method of `initialize-instance`
that fills in the slots. Try adding some work to do after it.

```lisp
(defclass scaled ()
  ((value :initarg :value :accessor scaled-value)))
(defmethod initialize-instance :after ((x scaled) &rest args)
  (when args
    (setf (scaled-value x) (* 2 (scaled-value x)))))
(scaled-value (make-instance 'scaled :value 21))
; clos => 42
```

In `make-guest-instance-from` find the call to `invoke`.
The object already exists when we pass it to the generic
function. The value returned by `make-instance` is that
object. Change the last form of the `:after` method to
return 1000 after the assignment. Check that the answer
is still 42.

Give the slot an `:initform` of 21 and omit `:value 21`.
What is `args` now? If you want every instance to be
scaled, what should you test instead?

[Next · Which parent comes first?](56-precedence.md)
