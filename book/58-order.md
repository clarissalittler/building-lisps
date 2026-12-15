# 58. Which argument wins?

Here is a smaller version of our problem with the printers.
Each method knows something the other doesn't.

```lisp
(defmethod choose-side ((x integer) y) 'left)
(defmethod choose-side (x (y integer)) 'right)
(list (choose-side 1 'a) (choose-side 'a 2) (choose-side 1 2))
; clos => (LEFT RIGHT LEFT)
```

If we counted specialized arguments we'd have a tie. We
could also try adding up the distances to the specializers
in the class precedence lists. That would give us a tie too.

Instead, compare the specializers from left to right. As
soon as we reach a position where they differ, that position
settles the matter. For the third call the first argument
is an integer. Its precedence list puts `integer` ahead of
`t`. We're done.

It helps to do the first two calls rather slowly. In
`(choose-side 'a 2)` the left method is out of the running
before we start worrying about priority. In `(choose-side 1 'a)`
the right one is out. Only the third call asks us to put
two methods in order.

Consequently “the first argument wins” is a dangerous
summary of the rule. If we stopped as soon as we found
a method with a wonderfully specific first parameter, we
might pick one whose second parameter couldn't possibly
accept the argument we gave it. Finish checking *all*
the arguments before comparing the survivors.

## Let the author set the order

Suppose the capabilities of the printer should settle a
disagreement before the kind of document does. I'd hate to
have to edit every call in the program to put the printer
first. Let's change the order of *comparison* and leave
the arguments where they are. Which of our three answers
could possibly change?

```lisp
(defgeneric choose-again (x y)
  (:argument-precedence-order y x))
(defmethod choose-again ((a integer) b) 'left)
(defmethod choose-again (a (b integer)) 'right)
(list (choose-again 1 'a) (choose-again 'a 2) (choose-again 1 2))
; clos => (LEFT RIGHT RIGHT)
```

Use the names in `defgeneric` to convert the requested order
to argument positions. Here we get `(1 0)`. The methods can
give their parameters whatever names they like. Only the
comparison order changes. Argument expressions are still
evaluated from left to right.

Implement [the comparison](https://www.lispworks.com/documentation/HyperSpec/Body/07_ffab.htm)
in `more-specific-p` in [methods.lisp](../src/methods.lisp).
Filter the method list before sorting. What would `position`
return if a class we were comparing didn't even appear on
the argument's precedence list?

## A single distinguished object

I'd like zero to have a method of its own.

```lisp
(defmethod classify ((n integer)) 'ordinary)
(defmethod classify ((n (eql 0))) 'zero)
(list (classify 7) (classify 0) (classify 7))
; clos => (ORDINARY ZERO ORDINARY)
```

An `eql` specializer carries the value of an expression
evaluated when we define the method. The object it holds
can be as ordinary as the number zero. Test the argument
against that value with `eql`. Among applicable methods, a
matching `eql` specializer wins over a class specializer **at
the position being compared**.

```lisp
(defmethod vote ((x integer) y) 'number)
(defmethod vote (x (y (eql 0))) 'zero)
(list (vote 2 0) (vote 'x 0))
; clos => (NUMBER ZERO)
```

A more precise second specializer doesn't get a chance to
vote if the first argument has decided the election.

## Lab · When does the expression run?

What if I describe the distinguished object with a variable
and then change my mind about its value? A dispatcher that
looks up the variable on every call will quietly move the
method from one object to another. We can detect that move
by asking about both objects.

```lisp
(defparameter *special-number* 7)
(defmethod marked (x) nil)
(defmethod marked ((x (eql *special-number*))) t)
(setq *special-number* 8)
(list (marked 7) (marked 8))
; clos => (T NIL)
```

Evaluate the `defmethod` for the distinguished number again
after the assignment. Predict how many methods exist now.
Use `compute-applicable-methods` on 7 and 8 separately.

Then run that same definition a third time. In `put-method`
decide whether to replace an existing entry by comparing
its qualifier and *all* its specializers. Two separately
allocated records for `(eql 8)` designate the same choice.
Comparing the records themselves with `eq` would leave
duplicate methods behind.

We have an ordered list. So far we've only used its first
element. The rest of the list is about to become useful.

[Next · Who calls the next method?](59-combination.md)
