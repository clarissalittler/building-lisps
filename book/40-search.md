# 40. Let a failure choose the next answer

Find every ordered pair of numbers from `(1 2 3)` whose sum is 4.

I'd like to write the part of the program that matters to me
like this.

```lisp
(let ((x (choose '(1 2 3))))
  (let ((y (choose '(1 2 3))))
    (if (= (+ x y) 4)
        (setq solutions (cons (list x y) solutions)))
    (fail)))
```

The last line looks a bit ungrateful when we've just found a
solution. It means “go back and try the next alternative.” The
only thing `fail` needs to know is which alternative to try next,
and where to put it.

## Start with one choice

What is the continuation of the call to `choose` for `x`?
It's a procedure that takes one number, binds `x` to it and
runs the entire inner `let`. If we had that procedure, we
could let `choose` deliver the first element immediately and
save a way of delivering the second one later.

```lisp
(let ((fail nil) (log nil))
  (let ((x (call/cc
             (lambda (accept)
               (setq fail (lambda () (accept 2)))
               1))))
    (setq log (cons x log))
    (if (= x 1) (fail) log)))
; cek => (2 1)
```

Now add a second choice. If we simply assign a new value to
`fail` every time, what happens to the other values of `x`?
Before installing the failure procedure for `y` we must save
the previous one. When we run out of alternatives for `y`,
restore it and invoke it.

Try the search with only two values of `x` and no possible
values of `y`. How many times ought we to try to choose a
`y`? Twice. The first time we discover the empty list we
still owe the program a second choice of `x`. The second
time we're through.

The empty list looks exactly the same on both occasions.
The difference lies in what we're supposed to do on failure.
So just before we install a new answer to “What if this
doesn't work?” we'll save the old one. When we run out of
alternatives we can put it back and ask it the same question.

## The entire search

There is still one case we haven't accounted for. What was
the value of `fail` *before the first choice*? Once we've
tried every pair, one last failure should hand us the answers
we've accumulated. That gives us a use for a second saved
continuation, this time at the outside of the whole search.

Here's [search.lisp](../examples/search.lisp). Cover up the
second `call/cc` for a moment and follow the definition of
`choose`.

```lisp
(let ((fail nil) (choose nil) (solutions nil))
  (setq choose
    (lambda (xs)
      (let ((previous fail) (try nil))
        (call/cc
          (lambda (accept)
            (setq try
              (lambda (rest)
                (if (null rest)
                    (progn (setq fail previous) (fail))
                    (progn
                      (setq fail (lambda () (try (cdr rest))))
                      (accept (car rest))))))
            (try xs))))))
  (call/cc
    (lambda (done)
      (setq fail (lambda () (done solutions)))
      (let ((x (choose '(1 2 3))))
        (let ((y (choose '(1 2 3))))
          (if (= (+ x y) 4)
              (setq solutions (cons (list x y) solutions)))
          (fail))))))
; cek => ((3 1) (2 2) (1 3))
```

Each invocation of `choose` has its own cells for `previous`
and `try`. All of them share the cell for `fail`. The procedure
for the next alternative closes over `rest`, a parameter of this
particular call to `try`. That procedure is an ordinary closure.
The `accept` it will eventually invoke is a continuation.

Now uncover `done`. It is the continuation of the entire search.
When the very first choice runs out, we call the original failure
procedure. It gives `done` whatever solutions we have accumulated.
This also deals nicely with a search that finds nothing.

## Trace just the first four attempts

| `x` | `y` | What the next failure will do |
| ---: | ---: | --- |
| 1 | 1 | Try 2 for `y` |
| 1 | 2 | Try 3 for `y` |
| 1 | 3 | Find `y` exhausted and try 2 for `x` |
| 2 | 1 | Try 2 for the new `y` |

On the third line we recorded our first solution. Invoking
the older continuation leaves that change in place. The same
property that let us keep the running count in Chapter 38 lets
us collect all the answers here. If you wanted a tentative
assignment to be undone on backtracking, what would you have
to add to the failure procedure?

## Lab · Change the question

```sh
sbcl --script run.lisp cps < examples/search.lisp
sbcl --script run.lisp cek < examples/search.lisp
```

1. Replace 4 with 7. Expect `NIL`. Replace either list of choices
   with `'()`. You should get the same answer without attempting
   the addition.
2. Put a third `choose` inside the second, range over the same
   three numbers and require the total to be 6. Predict the
   number of solutions before running it. There are six orders
   of 1, 2, 3, and one more possibility.
3. Add an `attempts` cell outside the search. Increment it once
   per complete candidate. Return it alongside the solutions.
   For three choices you should see 27 attempts.

Use `(practice :cps)` and `(practice :cek)` to run your work
against the examples. Both include the earlier Lisp-1 programs.
The wind examples run on the CEK machine alone.

## Back to the tree

We started with a question about one suspended addition. By now
we've used the same idea to suspend a search with an arbitrary
amount of work still to do. We built two evaluators in Common
Lisp and wrote the search in the language they implement. The
evaluator has no instruction for choosing an alternative.

Here's a question I find particularly interesting. Suppose I
want the first answer now and the second one tomorrow. Which
pieces of this search would I need to write to a file? Start
with `fail` and follow every pointer. At what point do you
wish you had defunctionalized one more thing? Revisit your drawing
when we choose an [image format](71-images.md).

[Next · How much of the rest?](41-reset.md)
