# 75. Three things a closure needs

In [Chapter 5](05-tower.md) we left ourselves a choice. We
could let a lambda in the implementing language stand for a
lambda in the language being implemented. Or we could keep
the information we'd need to make a call.

This time I'd like to stop between making the function
and calling it and be able to inspect everything we've kept.
We'll take the second option.

The guest reader gives us a list of forms. Take the first
one. What will it take to get from that piece of data to
the 42 we used to get in Chapter 4?

```lisp
(let ((x 40))
  (let ((f (lambda (y) (+ x y))))
    (let ((x 100))
      (funcall f 2))))
; guest-eval => 42
```

Write three items on an index card when you encounter the lambda.

```text
parameters     (Y)
body           (+ X Y)
environment    ((X . 40))
```

When you make the call, put `(Y . 2)` in front of the environment
on the card. Try putting it in front of the environment at the
call instead. Which answer do you get? You can make this mistake
without making a single mistake in addition.

## Split evaluation and application again

In [eval-guest.lisp](../bootstrap/eval-guest.lisp), `b-eval`
receives the expression, the lexical variable bindings and a
separate list of named functions. `b-apply` receives a function
designator or a card, evaluated arguments and that function list.
For a name, look in the function list first. A small set of
primitive names can go through the machine's `apply`. For a card,
bind the parameters and evaluate its body. Global recursive
calls find the current function list.

Replace `(funcall f 2)` above with `(f 2)`. There's the same
problem we had with the scorekeeper on the first page. The
call asks for a function binding. We stored the card in a
variable binding. We can still make that example fail, even
though we've changed the language implementing the evaluator.

Before going on, try a little substitution. Give the
parameter `x` of a function the list `(+ 20 22)` as
its value, and make the body simply `x`. The evaluator
looks up `x` and gives us back the list. It has no reason
to add the numbers. This is how we've been able to
manipulate source as data since Chapter 2.

Suppose the caller of our evaluator took the returned
list and asked for *its* value. Now we'd get 42. There's
a rather important interval between those two calls.
The first call could have rearranged the expression,
duplicated it, wrapped it in a conditional, or thrown
it away. That's enough room to fit a macro expander.

## Spend one evaluator twice

What would happen if we put the *unevaluated* operands on a
macro's card? Try this before writing a separate language for
macros.

```lisp
(defmacro choose (test yes) (list 'if test yes 0))
(list (choose t 42) '(choose t 42))
; guest-expand => ((LIST (IF T 42 0) (QUOTE (CHOOSE T 42))))
```

`b-prepare` walks the file in order, retaining macro definitions
for expansion and emitting ordinary definitions for execution.
Revisit a transformer's answer. Skip quoted data and the list of
formal parameters. Lower a parallel `let` to a lambda application.
Where are the initializers evaluated? Check against Chapter 74's
shadowing example.

```sh
sbcl --script tools/bootstrap-run.lisp expand lib/base.lisp bootstrap/rewrite.lisp
sbcl --script tools/bootstrap-run.lisp run lib/base.lisp bootstrap/rewrite.lisp
```

Find the `cond` in [rewrite.lisp](../bootstrap/rewrite.lisp)
and then find its expansion. Each successful walk returns a pair
of results in a list, the tree and the remaining budget. Failure
returns `nil`. The right child receives what the left child left
over. Compare with [the original](../target/simplify.lisp), where
a dynamic binding and a throw do that bookkeeping. The three calls
give `(((+ X 6) 2) (NIL EXHAUSTED) (X 2))`. The `run` command
checks both implementations, including the compiler we'll build next.

## Lab · Take a condition apart

We've just given up the convenience of a dynamic budget.
How much of the recovery machinery did we lose along with
it? Let's send the little evaluator a report from the big
one. We'll put everything we know about the failed rewrite
into a list, the one representation both evaluators are
particularly good at taking apart.

```lisp
; preload target/recover.lisp
(handler-case (recover-tree '(+ 0 (* 1 x)) 0)
  (budget-empty (c)
    (list 'budget-empty (stuck-node c) (proposed-value c))))
; conditions => (BUDGET-EMPTY (* 1 X) X)
```

The direct guest can interrogate an actual condition. The
[bootstrap test](../tests/bootstrap-tests.lisp) passes the resulting
list to a lambda in the smaller guest. Have that lambda return
the node and proposal. Could it still invoke `add-budget`?
Look up where the handler clause runs in [Chapter 50](50-handling.md).
Even shipping all the slots would leave out the dynamic extent
of the restart.

[Next · Compiling inside the machine](76-guest-compiler.md) · [Contents](../README.md)
