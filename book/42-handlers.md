# 42. Who answers this request?

I know what it costs to ship a book. I don't know what the
book costs. I'd like to write the calculation once, then run
it with a price from the catalogue, with no price available
and with two competing offers.

We could pass in a function to look up the price. The awkward
case is the one with two offers. I'd like to finish the same
calculation once for *each* price. In Chapter 41 we learned
how to save just that much work. Let's give the request a
name, `ask`, so we can tell which part of the program has
offered to answer it. Shipping is 2.

```lisp
(handle 'ask
  (lambda () (+ 2 (perform 'ask 'price)))
  (lambda (question resume) (resume 40)))
; effects => 42
```

The body asks for a price. Somewhere outside the body we supply
a policy for answering questions. The policy receives the
question and a procedure. Calling the procedure with 40 runs
the rest of the body with 40 as the result of the request.

What if we haven't got a price?

```lisp
(handle 'ask
  (lambda () (+ 2 (perform 'ask 'price)))
  (lambda (question resume) (list 'missing question)))
; effects => (MISSING PRICE)
```

The addition never happens. The handler has decided how much
more of the body to run. Here is a third policy.

```lisp
(handle 'ask
  (lambda () (+ 2 (perform 'ask 'price)))
  (lambda (question resume) (list (resume 10) (resume 40))))
; effects => (12 42)
```

These are three uses of an *effect handler*. We'll implement
one operation per handler, one payload per operation and
reusable resumptions. A payload can be a list.

Try writing `(lookup 'price prices)` in place of the request.
A lookup routine could certainly tell us the price. What
would it have to return in the missing case to keep the
addition from happening? A distinguished value like `nil`
would oblige the caller to check it. Then we'd have to
teach each of the other callers the same convention.

Here we've handed the decision about the addition to the
procedure answering the request. It can supply a number
and let the addition proceed, or it can leave the addition
quite happily waiting forever. The arithmetic code doesn't
have to know which policy we chose.

## One more kind of prompt

We already know how to cut the continuation. Generalize the
prompt record to hold a name, an operation clause and an
optional procedure for finishing a normal return.

```text
(:prompt NIL NIL NIL)              reset
(:prompt ASK clause finish)        handler
```

Reserve `nil` for `reset`. For `perform` require a symbol
other than `nil`. Compare names with `eq`. The first matching
prompt wins. While looking for it, copy the intervening
prompts too. We'll need them when we resume.

```lisp
(handle 'price
  (lambda ()
    (handle 'tax
      (lambda () (+ (perform 'price nil) (perform 'tax nil)))
      (lambda (x resume) (resume 2))))
  (lambda (x resume) (resume 40)))
; effects => 42
```

Draw the stack at the first request. If you drop the `tax`
handler while looking for `price`, you'll get an unhandled
operation at the second request.

## Which side does the clause run on?

For `shift`, we kept the receiver inside the matching reset.
Our operation clause runs **outside** the matching handler.
In `capture-effect` compare `boundary` with `(cdr boundary)`.
That single cdr lets a clause ask an enclosing handler for help.

```lisp
(handle 'ask
  (lambda ()
    (handle 'ask
      (lambda () (perform 'ask 20))
      (lambda (x resume) (resume (perform 'ask (* x 2))))))
  (lambda (x resume) (resume (+ x 2))))
; effects => 42
```

When we invoke a resumption we put its own handler back.
A second request in the resumed body therefore uses the
same policy. This is called a *deep* handler. For comparison,
see the [OCaml manual on deep and shallow handlers](https://ocaml.org/manual/5.3/effects.html).
Our examples depend on being able to resume more than once.

## Lab · Count the normal returns

Suppose both the price and the shipping charge have to be
looked up. I'd like to put a label on the finished bill.
If we attach it each time we answer a question, we might
find ourselves trying to add a labelled bill to a number.
Follow the computation all the way to its normal return.

```lisp
(handle 'ask
  (lambda () (+ (perform 'ask 1) (perform 'ask 2)))
  (lambda (x resume) (resume (* 10 x)))
  (lambda (answer) (list 'total answer)))
; effects => (TOTAL 30)
```

Why is there only one `total`? Follow the two `:respond`
frames through [continue-cek](../src/cek.lisp). An operation
clause returns directly to the caller outside the prompt.
Only a value delivered normally to a `:prompt` runs its
finish procedure. Each resumption supplies a fresh copy of
the prompt, and the second request removes one before it can
finish normally.

Change the operation clause to check whether `x` is 2. In that case just return `'cancelled`. Predict whether
you'll get a list or a symbol. Then run it.

The optional finish procedure may seem a small convenience.
We'll use it to change an entire computation that produces one
answer into one that produces a list of answers.

[Next · All the answers](43-choices.md)
