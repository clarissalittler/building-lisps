# 34. While we're away on the left

At the end of Chapter 33 we left our simplifier halfway through a
tree. Here it is again. Evaluate it by hand with a budget of two.

```lisp
; preload target/simplify.lisp
(multiple-value-list (simplify '(+ (* 1 x) (* 2 3)) 2))
; cl => ((+ X 6) 2)
```

Stop as soon as you get to `x`. Imagine I take away your copy of
the original input. What will you have to have written down in
order to finish?

Here's what I wrote.

```text
I've got 1. Multiply it by whatever I get next.
Then visit (* 2 3) and add the two results.
Finally report the answer and how much I spent.
```

The first two lines look annoyingly similar. In one I have a
result. In the other I have a piece of program I haven't run yet.
Getting that distinction right will take us quite a long way.

## Give the work a name

Start with the recursive call from [Chapter 13](../target/simplify.lisp).
For the moment assume our tree is a proper three-element list and
`combine` takes care of the arithmetic and the budget.

```lisp
(combine op (walk left) (walk right))
```

Suppose we stop the first call of `walk` just before it
returns. It has a perfectly good answer, say `X`. Could we
ask it to finish the job for us? It would have to remember
the operator, visit the right subtree, combine the results
and then do whatever the caller of `combine` was going to
do. That's rather a lot to expect of a function that was
just asked to simplify the symbol `X`.

Here's a way to ask without teaching the leaf case anything
about trees. Write the expression below on paper and draw a
box where the first result goes.

```text
(combine op [   ] (walk right))
```

Give the box a name, say `a`, and put a `lambda` around the
whole thing.

```lisp
(lambda (a) (combine op a (walk right)))
```

Now we have a function of one argument we can
hand to the left child. The left child can finish its job
by calling the function. And we've recovered the unfinished
work while it's still easy to recognize in the source.

There's one detail left. Once we have the result of `combine`,
who gets *that*? Our caller can play exactly the same trick
on us.

Give `walk` one more parameter, `k`, a function expecting the
simplified tree. A leaf used to return `x`. It now evaluates
`(funcall k x)`. For an internal node, spell out what to do with
the answer to the *first* call.

```lisp
(walk left
      (lambda (a)
        (walk right
              (lambda (b)
                (funcall k (combine op a b))))))
```

Read the first lambda as an answer to “and then what?” It remembers
`op`, `right` and `k`. Read the second the same way. It remembers
`op`, `a` and `k`. `combine` in this sketch is an ordinary returning
function. In the [worked version](../src/tree-cps.lisp) it takes
`k` too, so it can decide whether to deliver an answer at all.

This is *continuation-passing style*, or CPS. The caller supplies
the rest of the computation as an argument. Both calls to `walk`
are now tail calls. There is still work proportional to the depth
of the tree waiting somewhere. Where is it?

## Do it without depending on host tail calls

In Part VI we changed what happened at a tail call in our guest.
This time `walk` is written in the host. We'll arrange for it to
return a request to a loop. Try these two definitions in a scratch
package, or use the ones already loaded by `workbench.lisp`.

```lisp
(defstruct (request (:constructor later (fn &rest args))) fn args)

(defun trampoline (answer)
  (loop while (request-p answer) do
    (setf answer (apply (request-fn answer) (request-args answer))))
  answer)
```

Replace `(walk left k)` with `(later #'walk left k)`. Replace
`(funcall k x)` with `(later k x)`. Remember to make the change
*inside* the lambdas too. A request describes one call. The loop,
usually called a *trampoline*, does the calling.

Test the protocol before touching a tree.

```lisp
(trampoline (later (lambda (x) (later #'+ x 2)) 40))
```

The first request produces a second request. The second produces
42. Why bother with a structure? In the next chapter the final
answer might itself be a function. We'd quite like to be able to
return addition without inadvertently calling it.

## Spend the last unit

Now give the walker just one rewrite. By the time it tries to
turn `(* 2 3)` into 6, it has already turned `(* 1 x)` into `x`.
Somewhere a function is waiting to put the addition back
together. In Chapter 13 we used a nonlocal exit to prevent
that from happening. Here we get to decide whether to call
that function at all.

Open [tree-cps.lisp](../src/tree-cps.lisp). Read just `reduction`
and `simplify-cps`. `reduction` supplies an answer and a flag
saying whether this was a rewrite. Keep `spent` in a binding
shared by the local functions. On a rewrite at the limit, return
the private host marker `:exhausted` directly to the loop. Which
of the waiting functions will it call? None of them.

The initial continuation is `#'list`. Success packages even a
single leaf in a one-element list. We can distinguish the
successful simplification of `nil` from failure, then return
the same two values as the original guest program.

## Lab · Turn the budget down

Start `sbcl --load workbench.lisp` and enter
`(in-package :building-lisps)`. These are **host** forms.

```lisp
(let ((tree (read-one "(+ (* 1 x) (* 2 3))")))
  (loop for limit from 0 to 3
        collect (multiple-value-list (simplify-cps tree limit))))
```

Ignoring package prefixes, expect two `(NIL EXHAUSTED)` results
followed by two `((+ X 6) 2)` results. Draw the waiting functions
at the moment the budget of one runs out. Notice that we don't
even try to combine the root.

## Lab · Finish the drawing

Try replacing each of the two lambdas with a list containing a
tag and its free variables. Store the older continuation in the
tail of the stack. Call the record waiting for a left result
`:left` and the one waiting for a right result `:right`.
Give yourself two modes, `:walk` for visiting a subtree and
`:give` for delivering a value to the top record.

Here are successive states starting at the `x` where we stopped.
I've written the top record first.

| Mode | Tree or answer | Waiting records |
| --- | --- | --- |
| Walk | `x` | `(:right * 1) (:left + (* 2 3))` |
| Give | `x` | `(:right * 1) (:left + (* 2 3))` |
| Give | `x` | `(:left + (* 2 3))` |
| Walk | `(* 2 3)` | `(:right + x)` |

The first two rows hold exactly the same data. What changed is
what we propose to do with it. The next step spends one unit
reducing `(* 1 x)`. The last step exchanges the subtree we're
waiting to visit for the answer we just computed.

Finish the table. Write the loop, then compare with
`simplify-frames` in the second half of `tree-cps.lisp`.
Compare your record for a pending right subtree with the
[explicit budget](../bootstrap/rewrite.lisp) in the last part. Which
version makes the order of the two walks easier to change?
Repeat the budget experiment with `simplify-frames` in place
of `simplify-cps`. We'll do this transformation systematically
on an entire evaluator shortly. First I'd like to see what an
evaluator looks like when *every* answer goes through a continuation.

[Next · An evaluator that returns requests](35-cps.md)
