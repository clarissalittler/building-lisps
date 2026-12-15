# 50. Before and after cleanup

Suppose a program has trouble reading a file. I'd like to look
at the stream to find out how far it got. I'd also like to close
the file before I ask you to choose another one. Those two
jobs have to happen on opposite sides of the cleanup.

Let's arrange to see the difference without opening a file.
We'll bind `*phase*` to `inside` for as long as the file would
have been open. A `handler-bind` function and a `handler-case`
clause will each record what they see. Put the cleanup in
the log too. Which entries do you expect on either side of it?

```lisp
(defparameter *phase* 'outside)
(let ((log nil))
  (handler-case
      (handler-bind
          ((error (lambda (c)
                    (when (typep c 'error)
                      (setq log (cons *phase* log))))))
        (let ((*phase* 'inside))
          (unwind-protect (error 'error)
            (setq log (cons 'cleanup log)))))
    (error () (setq log (cons *phase* log))))
  log)
; conditions => (OUTSIDE CLEANUP INSIDE)
```

Read the log backwards again. The answer depends on which
of two perfectly reasonable things we mean by *deals with*.

1. The function installed by `handler-bind` sees `inside`.
   We're still in the call to `error`. That handler returns.
2. The handler installed by `handler-case` elects to leave.
   On the way out we run the cleanup.
3. The **body of the clause** sees `outside`. We've already
   left the `let` that established the inner binding.

Where in that sequence could we inspect a stream that the
cleanup was about to close?

The condition itself can survive the cleanup quite nicely.
Suppose we put the name of the stream in one of its slots.
We can still print that name after closing the stream.
What we've lost is the opportunity to read one more character
from it.

This gives us a way to implement both behaviors with a
single search for handlers. Whenever the search finds a
match, call a function right there. For `handler-bind` it's
the function the programmer gave us. For `handler-case`
we'll supply a very small function of our own whose sole
job is to get the condition out to the waiting clause.
The exit will take care of the intervening cleanups.

## Write the transfer by hand

A `handler-bind` function can leave just as well as it can
return. Give it a lexical destination outside the protected
form and pass the condition to that destination.

```lisp
(defparameter *phase* 'outside)
(let ((problem
        (block escape
          (handler-bind ((error (lambda (c) (return-from escape c))))
            (let ((*phase* 'inside))
              (error 'error))))))
  (list *phase* (typep problem 'error)))
; conditions => (OUTSIDE T)
```

There is a trap in generalizing this code. Suppose the
protected expression were to return a condition as an
ordinary value. How would we tell which route it took?

```lisp
(handler-case (typep (make-condition 'error) 'error)
  (error () 'caught)
  (:no-error (answer) (list 'returned answer)))
; conditions => (RETURNED T)
```

Try returning the object directly and moving the `typep`
test into the `:no-error` clause. The outcome should be
the same. Creating an error object has no control effect.

## Two routes out

Open [call-case](../src/conditions.lisp). The code below
is host Common Lisp. Trace it first with a `body` that
returns two values, then with a `body` that throws a
procedure of no arguments to `key`.

```lisp
(defun call-case (body)
  (let ((key (gensym)))
    (funcall (catch key (return-from call-case (funcall body key))))))
```

An ordinary return leaves `call-case` immediately, carrying
all the values with it. On the other route the `catch`
returns a procedure. By the time we call it, the dynamic
bindings made inside `body` have been undone.

In `deferred-handler` close that procedure over the
condition, the selected clause and the lexical environment
of the `handler-case`. Calling the procedure binds the
clause variable, if present, and evaluates the forms.
The guest can neither guess the fresh key nor catch the
transfer with a guest `catch`.

## Lab · Where does normal processing live?

Suppose the computation succeeds and I make a mistake
while processing its answers. Is that mistake still covered
by the handler I installed for the computation? Give the
processing code a deliberate error and put a second handler
around the whole business so we can see who catches it.

```lisp
(handler-case
    (handler-case (values 19 23)
      (error () 'inner)
      (:no-error (x y)
        (if (= (+ x y) 42) (error 'error))))
  (error () 'outer))
; conditions => OUTER
```

For the [normal-return clause](https://www.lispworks.com/documentation/HyperSpec/Body/m_hand_1.htm)
we have to remember all the values, leave the handler group
and *then* bind the parameters. Move that call inside the
dynamic binding in `eval-handler-case`. What happens to
this example? Put it back and try an expression that
returns zero values.

We can now inspect the exhausted budget and we can leave the
simplifier. What we still need is a way for the simplifier
to tell us exactly which repairs it knows how to make.

[Next · An offer with a lifetime](51-restarts.md)
