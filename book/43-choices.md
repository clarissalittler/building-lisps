# 43. All the answers

Before opening [the search from Chapter 40](../examples/search.lisp),
try to remember which part of the program was responsible for
trying the next value of `y`. Which part knew how to go back
to choosing values of `x`?

Here's an alternative starting point. Write a program to solve
the problem once, assuming somebody will tell us which numbers
to use. Begin with one choice.

```lisp
(handle 'choose
  (lambda () (* 10 (perform 'choose '(1 2 3))))
  (lambda (xs resume) (resume (car xs)))
  list)
; effects => (10)
```

We've made one fairly important decision already. An ordinary
answer becomes a one-element list. In this example the
resumption behaves like a function that multiplies its input
by ten and puts the answer in a list. What should we return
if we have no alternatives?

## An empty list of answers

```lisp
(handle 'choose
  (lambda () (car (perform 'choose nil)))
  (lambda (xs resume) nil)
  list)
; effects => NIL
```

The `car` never runs. Compare that with a successful computation
whose answer happens to be `nil`.

```lisp
(handle 'choose (lambda () nil) (lambda (xs resume) nil) list)
; effects => (NIL)
```

Let's see what that last argument, `list`, has bought us.
The handler wants to combine the answers from different tries.
If every successful try gives us a list containing one answer
and a failed try gives us the empty list, `append` does exactly
the bookkeeping we need. A success whose value is itself a
list still counts as one success. It's safely inside another
pair of parentheses.

Now comes the useful bit. A try may itself encounter a choice
and produce *several* successes. We can still hand the resulting
list to exactly the same `append`. This is why we took such
care over the difference between no answers and one empty
answer.

Now write the general clause. Invoke `resume` once for each
alternative. Each invocation already returns a list of answers.
Use `append` to concatenate them. The `effects` environment
adds `append` and `reverse` to the Chapter 3 primitives.

## Two choices

Let's bring back the search for pairs that add up to 4.
Suppose we resume the first choice with 1. The computation
we've just resumed asks us to make another choice. Who will
answer that request, and what will the first resumption
return after we've tried all three values of `y`?

```lisp
(handle 'choose
  (lambda ()
    (let ((x (perform 'choose '(1 2 3))))
      (let ((y (perform 'choose '(1 2 3))))
        (if (= (+ x y) 4)
            (list x y)
            (perform 'choose nil)))))
  (lambda (xs resume)
    (let ((all nil))
      (setq all
        (lambda (rest)
          (if rest
              (append (resume (car rest)) (all (cdr rest)))
              nil)))
      (all xs)))
  list)
; effects => ((1 3) (2 2) (3 1))
```

Run `sbcl --script run.lisp effects < examples/choices.lisp`.
Run `sbcl --script run.lisp cek < examples/search.lisp` too.
The same three pairs appear in opposite orders. In Chapter 40
we pushed each solution onto a list. Here the arguments to
`append` are evaluated from left to right and the lists are
joined in that order.

Consider the call `(resume 2)` at the outer choice. It binds
`x` to 2 and encounters another `perform`. The reinstalled
handler receives a new resumption that binds `y`. Here are the
three results it gets back.

| `y` | Result of resuming |
| ---: | --- |
| 1 | `NIL` |
| 2 | `((2 2))` |
| 3 | `NIL` |

The inner handler returns `((2 2))` to the outer `all`. We
haven't had to give either invocation of `all` the address
of the other or maintain a mutable failure procedure.

## Lab · What gets repeated?

How many times do we add `x` and `y`? How many times does
the clause run? Instrument them separately. Surround the
whole handler with a `let` binding `attempts` and `requests`
to zero. Add a `setq` before the test and another at the
start of the clause. Make a list of the handler result and
the two counters, in that order.

I get nine attempts and ten requests. There's one request for
`x`, three for `y` and six requests with no alternatives.
If you get just four requests, check how you treated failure.

Try returning `nil` directly from the false arm. Every failed
attempt now completes *normally*. The finish procedure faithfully
wraps its answer. Count the extra elements.

The [complete example](../examples/choices.lisp) eagerly searches
every branch. Even the caller interested only in the first pair
pays for the lot. Getting one answer at a time will take a
different policy for the resumption.

[Next · A conversation in two directions](44-coroutines.md)
