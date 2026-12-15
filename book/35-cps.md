# 35. An evaluator that returns requests

In the tree walker we could predict what would happen after
we'd visited the left child. In the evaluator that depends
on what sort of expression the child belongs to. An integer
might be the first argument of an addition, the test of an
`if`, or the entire program. It would be a shame to complicate
our implementation of integers to account for this variety.

So we'll give every call to the evaluator a third argument,
the continuation. What does it remember?
In the addition it remembers which arguments we have left
to evaluate. In the conditional it remembers the two branches.
At the very outside, all it has to do is give us our answer.
In each case the integer rule can do the same thing. Deliver
the number to whoever asked for it.

To see what belongs in that third argument, let's go back to
Chapter 3. Stop the following program just after it has found
the value of `f` in the call. Are we ready to add yet? Which
part of the old evaluator remembers the 40 and the 2 for us?

```lisp
(let ((f +))
  (f 40 2))
; cps => 42
```

Start with [one.lisp](../src/one.lisp) open beside
[cps.lisp](../src/cps.lisp). The small size of the former is
suddenly a considerable virtue. We can account for every place
it waits for something to return.

This part of the book is a branch from Chapter 3. Both new
evaluators read one form, have one namespace and produce one
value. We'll borrow two control operations from Scheme. We'll
keep our existing syntax, left-to-right evaluation and `nil`
as the only false value. The `cl`, `vm`, `heap` and `opt`
commands still run the Common Lisp project.

## Follow a conditional

Write `cps-eval` with parameters `form`, `env` and `k`.
Begin with literals, variables and quotation. The last two
arguments to `later` in the variable case are easy to muddle.
We look up the name now and ask the driver to deliver its value.

```lisp
((symbolp form) (later k (lookup form env)))
```

The old conditional could call `ev` inside a host `if`. Suppose
we tried that with `cps-eval`. A request is true in Common Lisp.
We'd have written a surprisingly cheerful implementation of `if`.

```lisp
(if (= 3 4) (car 0) 42)
; cps => 42
```

What should we do when the test result arrives? Give it to a
function that chooses the expression to evaluate. Pass the
original continuation straight through to the chosen arm.

```lisp
(later #'cps-eval test env
       (lambda (v) (later #'cps-eval (if v yes no) env k)))
```

Circle the free variables of this lambda. There are four,
`yes`, `no`, `env` and `k`. We're going to use those circles
in Chapter 36.

## There's a call inside the call

In our Lisp-1, finding the function to call can involve
running an arbitrary program. If we start evaluating its
arguments too soon we'll get a different answer. Let's
have the operator set a counter, the first two arguments
change it and the last one report what happened.

```lisp
(let ((x 0))
  ((progn (setq x 1) list)
   (setq x (+ x 1))
   (setq x (* x 10))
   x))
; cps => (2 20 20)
```

Evaluate the operator first. On receiving a procedure, arrange
to evaluate the operands one at a time. The old `mapcar` had
a considerable amount of control flow tucked away in it. Make
that explicit by writing `cps-args` with five parameters.

| Parameter | After the first operand |
| --- | --- |
| `fn` | The procedure for `list` |
| `remaining` | The multiplication assignment and `x` |
| `rev` | `(2)`, arguments so far in reverse order |
| `env` | An environment in which `x` is now 2 |
| `k` | Whoever wants the completed list |

Each argument gets a continuation that adds the value to `rev`
with `cons`. When we run out of expressions, `reverse` the
values and request `cps-invoke`. Use the nondestructive
`reverse`. Chapter 38 will make us particularly glad we did.

A primitive application can compute its answer and hand it to
`k`. A guest closure extends its **saved** environment and asks
`cps-body` to evaluate its body with `k`. The caller's environment
may survive in an argument continuation, but the callee still
uses lexical scope.

## A small economy

Two more continuations will do. For `setq`, find the binding cell
and keep it until the new value arrives. Write the value into
the cell and pass it on. For a sequence, discard an intermediate
result and continue with the remaining forms. Hand the final form
the original `k`. An empty sequence delivers `nil`.

What about `let`? Translate the following pair of examples by hand
and compare them.

```lisp
(let ((x 40))
  (let ((x 1) (y (+ x 2))) (list x y)))
; cps => (1 42)
```

```lisp
(let ((x 40))
  ((lambda (x y) (list x y)) 1 (+ x 2)))
; cps => (1 42)
```

`let-call` does this rewriting. It works here because all the
initializers use the surrounding environment. Try it on a
sequential `let*` on paper and see which example gives us trouble.

## Lab · Stop after a single request

From the host workbench, in the `building-lisps` package, try

```lisp
(let ((request (cps-eval (read-one "(if nil 0 42)")
                         (control-env) #'identity)))
  (list (first (request-args request)) (trampoline request)))
```

Expect `(NIL 42)`. The first element reports the form we're
about to evaluate. Who saved the two arms?

Write `my-cps` in `work/my.lisp`. It takes a form and starts
the driver with `#'identity` as the last continuation. Run
`(reload)`, `(practice :cps 3)` and `(practice :cps 35)`.
Leave the two unfamiliar cases at the start of `cps-invoke`
until Chapter 37.

[Next · Five lambdas become a machine](36-frames.md)
