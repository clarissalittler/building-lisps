# 3. What survives a function call?

Think back to the scorekeeper. I can give our calculator the
score. If I want to switch from awarding points to taking them
away I still have to edit the expression that does the arithmetic.

Let's try a smaller change than writing a function of our own.
We already have addition. Can we give it another name? The
`one` in the comment names the evaluator we're about to write.
Try to follow the example through the old one first.

```lisp
(let ((f +))
  (f 20 22))
; one => 42
```

There are two problems. Bare `+` asks for a variable, and the initial
variable environment is empty. If we fix that, `(f 20 22)` still looks up
`f` in a freshly minted primitive table. We have, more or less by
accident, given our calculator two namespaces.

It's worth making the two repairs separately. Give the calculator
a binding for `+` in its variable environment by passing the
whole primitive table as an explicit second argument at the
host prompt.

```lisp
(calculate (read-one "(let ((f +)) f)") (primitives))
```

You should see a printed function object. When we entered the
body of the `let` there was a pair whose car was `F` and whose
cdr was the host function for addition. Now change the body
from `f` to `(f 20 22)`. We go to the trouble of constructing
a whole new table that we can be quite sure doesn't contain
a binding for `f`.

There is something familiar about the repair. We already know
how to ask for the value of an expression in the current
environment. We've just been unwilling to do that for the first
element of a list.

## Remove a distinction

Copy [calc.lisp](../src/calc.lisp) into your work file, renaming
`calculate` to `my-one` throughout. Give `env` the default value
`(primitives)`. Change the ordinary call to
`(apply (ev op) (mapcar #'ev args))`. Leave the special cases alone.

You now have a *Lisp-1* in the sense in which we'll use the term.
One environment supplies both the value of a variable and the function
to call when that variable appears in operator position. Moreover,
we've chosen to allow any expression there.

```lisp
((if (< 1 2) + -) 20 22)
; one => 42
```

Try `(let ((+ *)) (+ 6 7))`. Then try binding `if` to multiplication.
The `case` in your evaluator still intercepts a list that starts with
`if`. In this language special syntax has priority. Counting namespaces
doesn't settle every question about the treatment of names.

## Make a function

So far we've been passing around functions somebody else wrote
in Common Lisp. Let's write one in the guest. There's a mildly
surprising question about when to do the addition in
`(lambda (y) (+ x y))`. We certainly can't do it when we see the
lambda. We don't know `y` yet. But if we put everything off until
the call, we may have forgotten what `x` meant.

Suppose evaluating `(lambda (y) (+ x y))` returned the list
`((Y) (+ X Y))`. It records what we need to bind and what we need to do.
Run this experiment on paper using just those two fields.

```lisp
(let ((x 40))
  (let ((f (lambda (y) (+ x y))))
    (let ((x 100))
      (f 2))))
; one => 42
```

When you finally need a value for `x`, which environment do you have
handy? The one containing 100. If you use it, you get 102. If you want
the occurrence of `x` to refer to the binding that encloses the source
of the lambda, you need to remember something when you encounter it.

Go back to our local `ev` in the calculator. It had a parameter,
`part`, and it *also* used `env`, a variable belonging to the
surrounding call to `my-calc`. When we handed `#'ev` to `mapcar`
we could count on SBCL to remember which `env` went with it.
That's the service we want to offer our own functions. A function
together with the bindings it needs from its surroundings is a
*closure*. We'll build one out of parts we can inspect.

Use the supplied `closure` structure in [one.lisp](../src/one.lisp).
The constructor is `(close-over params body env)`. The optional fourth
field can wait. Store `body` as a list of forms, even when there's only
one. Construct the closure without evaluating any of them.

```lisp
(lambda (destructuring-bind (params &rest body) args
          (close-over params body env)))
```

This is another clause in the evaluator's `case`. It returns a record.
A host `apply` has no idea how to call one. Replace the ordinary call
case with two steps. First evaluate the operator and arguments in the
caller's environment. Then decide how to apply the result.

```lisp
(let ((fn (ev op))
      (values (mapcar #'ev args)))
  (etypecase fn
    (function (apply fn values))
    (closure
     (let ((inner (extend (closure-params fn) values (closure-vars fn))))
       (sequence-value (closure-body fn)
                       (lambda (x) (my-one x inner)))))))
```

`extend` checks the arity before pairing names with arguments. If you
use a loop that stops at the end of the shorter list, a missing argument
might silently pick up an outer binding of the same name. Try
`(let ((x 99)) ((lambda (x) x)))`. Demand an error.

We can finally try the scoring rule from the beginning of the book.

```lisp
(let ((f (lambda (x) (+ x 1))))
  (f 41))
; one => 42
```

Put a finger on `(ev op)` in the code you just wrote. When we
reach `(f 41)`, `op` is the symbol `f`. Evaluating it finds the
closure stored by `let`. Now move your finger to `extend`.
Which name gets paired with 41? It's `x`, the parameter we
saved when we made the closure. Change `+` to `-` and follow
the same two lookups on the way to 40.

### Trace the two environments

Here are the bindings that matter for [the scope experiment](../examples/scope.lisp).
Arrows point toward older environments. `F` is the closure record.

```text
E0  primitives
E1  x = 40  ──▶ E0            F = ((y), ((+ x y)), E1)
E2  f = F   ──▶ E1
E3  x = 100 ──▶ E2            evaluate f and 2 here
E4  y = 2   ──▶ E1            evaluate (+ x y) here
```

If that jump from `E4` to `E1` seems a little too convenient,
change the call from `(f 2)` to `(f x)`. Which `x` are we
passing? We haven't entered the body yet. We look up `f` and
`x` in `E3` and get a closure and 100. Only *then* do we make
`E4` with `y` bound to 100. Inside the body we get 40 for `x`.
Two occurrences of the same name have just contributed two
different numbers to the same addition.

```lisp
(let ((x 40))
  (let ((f (lambda (y) (+ x y))))
    (let ((x 100))
      (f x))))
; one => 140
```

**Make the bug happen.** Substitute `env` for `(closure-vars fn)`.
Run the scope experiment again. Now `E4` points at `E3`. The resulting
102 is a small example of dynamic scope. Try a version where the
function outlives the call that created it.

```lisp
(let ((add40 ((lambda (x) (lambda (y) (+ x y))) 40)))
  (add40 2))
; one => 42
```

With your change, the interesting symptom here is an unbound variable.
No caller has an `x`. Restore the saved environment before continuing.

## What exactly did we save?

So far a clever implementation could have looked up all the free
variables when it made the closure and saved a copy of each value.
Let's give that implementation a problem.

Extend `let` to accept a list of body forms. Run them with
`sequence-value` in the extended environment, returning the last result
or `nil` for an empty body. Add `progn` using the same helper in the
current environment. Finally add a one-pair version of `setq`.

```lisp
(setq (destructuring-bind (name rhs) args
        (setf (cdr (binding name env)) (ev rhs))))
```

The left side is a name. Evaluating it would hand us the old value,
which is almost comically useless for finding the pair to update. The
`cdr` of the existing pair is our storage location. Adding a new pair
to the front of one environment would leave the other references
pointing at the old one.

```lisp
(let ((n 10))
  (let ((advance (lambda () (setq n (+ n 1))))
        (inspect-n (lambda () n)))
    (advance)
    (advance)
    (inspect-n)))
; one => 12
```

Draw the arrows from both closures to the same `(N . 10)` pair.
Cross out 10 twice, once for each assignment, keeping the arrows in
place. The closures share a *binding*. Our choice of association lists
made this work almost for free. A compiler that wants to keep `n` in a
register has more explaining to do.

## Lab · Separate calls, shared state

Suppose we're keeping score for two players. Each player needs
a way to advance the score and a way to ask what it is. Both
operations had better agree about the score. The players would
probably prefer that we stop sharing at that point.

We'll return the two operations in a list, with the one that
changes the score first. Draw a line around the functions
that ought to see each change.

```lisp
(let ((make-counter
        (lambda (n)
          (list (lambda () (setq n (+ n 1)))
                (lambda () n)))))
  (let ((a (make-counter 10))
        (b (make-counter 20)))
    (list ((car a)) ((car a)) ((car (cdr a))) ((car (cdr b))))))
; one => (11 12 12 20)
```

Count the calls in `((car a))`. Remove the outer parentheses and inspect
the result. Now build a third counter by binding `c` to `a` in an inner
`let`. Predict what happens to `a` when you advance `c`.

**Check your reasoning.** Two calls to `make-counter` allocate two
different pairs named `n`. Each call also allocates two closures sharing
its own pair. Binding `c` to `a` makes one more way to get to the first
two closures. Advancing `c` once after the original experiment makes
`a`'s observer return 13. There is no third pair named `n`.

Read the [worked evaluator](../src/one.lisp) and compare the
[HyperSpec's closure example](https://www.lispworks.com/documentation/HyperSpec/Body/03_ad.htm).
The example uses `funcall`. That's the next small piece of syntax with
a considerable amount to tell us.

[Next · A second place to look](04-namespaces.md)
