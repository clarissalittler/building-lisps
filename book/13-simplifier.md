# 13. The simplifier

When we started this part we wanted to turn `(+ (* 1 x) (* 2 3))`
into `(+ x 6)`. Count the changes. What should the caller see
if we allow two, and what should it see if we allow only one?
After the failed attempt, what's left in the *caller's* budget?

A special variable lets each recursive call spend from the
same budget. Multiple values let us report what we spent.
A nonlocal exit lets us give up partway through a tree.
We've tried each of those in isolation. Let's see whether they
still work when one interrupts another.

Open [target/simplify.lisp](../target/simplify.lisp). Until now
we could ask somebody else's Lisp to run the whole file. Leave
the file alone and try it on ours.

```sh
sbcl --script run.lisp cl < target/simplify.lisp
```

You should see one list.

```text
(((+ X 6) 2) (NIL EXHAUSTED) (X 2) 0)
```

The first three entries describe three traversals of expression trees.
The last is the value of a global variable. I think it's worth being
rather pleased about that last zero.

To experiment, start `sbcl --script run.lisp repl target/simplify.lisp`.
That loads the file into the guest before the first prompt. The
preload comment in each exercise tells the book's test runner to do
the same thing. You can omit it when typing.

Keep the first two calls on a scrap of paper. We'll use the same
tree to ask [what work is pending](34-walk.md), [what went wrong](48-conditions.md)
and [who gets to choose a rewrite](57-generics.md). The last step
will be to [run it in a Lisp written in our Lisp](75-guest-eval.md).
The budget of one is at least as useful as the successful case.

## Read the caller first

The input is a binary tree over addition and multiplication. Its leaves
are integers or names. A rewrite may remove an identity or perform
arithmetic on two integers. There is a limit on how many rewrites
we're willing to pay for. Visiting a node is free.

```lisp
; preload target/simplify.lisp
(multiple-value-list (simplify '(+ (* 1 x) (* 2 3))))
; cl => ((+ X 6) 2)
```

There are two quite different uses of `*` on this page. In the
quoted input the two occurrences are symbols in lists. The
simplifier can notice the 1 in `(* 1 x)` and return `X`
without anybody ever asking for the value of `x`. In `(* 2 3)`
we know both operands and can actually call multiplication.
If we'd given the input directly to Chapter 2's calculator,
it would have stopped at the unbound variable and we'd never
have reached the second multiplication.

Now put yourself in the position of the code handling the
outer `+`. If you're going to decide whether either operand
is zero, would you rather look before or after simplifying
the children? Try `(+ (* 0 7) x)`. The zero you want is
one multiplication away.

Before reading `combine`, draw a postorder traversal. That
means finishing both children before visiting their parent. Include one
row for each internal node and two columns for its children **after**
simplification.

| Original node | Left | Right | Result | Budget left |
| --- | --- | --- | --- | --- |
| `(* 1 x)` | 1 | `X` | `X` | 9 |
| `(* 2 3)` | 2 | 3 | 6 | 8 |
| `(+ (* 1 x) (* 2 3))` | `X` | 6 | `(+ X 6)` | 8 |

The default argument supplied 10. The final subtraction gives 2.
Notice that the function named by `op` in `(funcall op a b)` is
found in the global function table. The symbol came from a quoted
tree. We never ask the host to evaluate that tree.

## Read the exit next

Find the definition of `with-rewrite-limit`. Expand the following
call by hand before you ask the guest to do it.

```lisp
; preload target/simplify.lisp
(macroexpand-1 '(with-rewrite-limit 1 (spend-rewrite) (spend-rewrite)))
; cl => (LET ((*REWRITES-LEFT* 1)) (CATCH (QUOTE EXHAUSTED) (SPEND-REWRITE) (SPEND-REWRITE)))
```

The REPL prints a second answer, `T`, because an expansion occurred.
The expectation above checks the primary result. `spend-rewrite`
was defined outside the macro's expansion. The dynamic binding lets
it find the budget. The dynamic catch lets it abandon the remainder
of the traversal, including the subtraction in `simplify`.

```lisp
; preload target/simplify.lisp
(multiple-value-list (simplify '(+ (* 1 x) (* 2 3)) 1))
; cl => (NIL EXHAUSTED)
```

Follow the first traversal again with only one unit. After simplifying
the left child we have zero left. Folding the right child requires the
second rewrite. At that point `throw` transfers both results. Now
consider a program which uses up its entire budget **successfully**.

```lisp
; preload target/simplify.lisp
(list (multiple-value-list (simplify '(+ 0 (* 1 x)) 2))
      (multiple-value-list (simplify '(+ x y) 0))
      (multiple-value-list (simplify 'nil 0)))
; cl => ((X 2) ((+ X Y) 0) (NIL 0))
```

The last result is why looking at the primary value alone would be
a poor way to detect failure. Move the exhaustion check to immediately
after the decrement in your own copy. Which successful call now fails?
What happens when the initial budget is zero and a rewrite is needed?

## Lab · A budget inside a budget

I'd like to hire your simplifier to do a small job in the
middle of a larger one of my own. If I give you a separate
budget and you run out, will I ever get to finish my job?
Keep track of the money *and* the two places we might land
when you give up.

```lisp
; preload target/simplify.lisp
(list (with-rewrite-limit 3
        (spend-rewrite)
        (list (multiple-value-list (simplify '(+ 0 x) 0))
              *rewrites-left*))
      *rewrites-left*)
; cl => (((NIL EXHAUSTED) 2) 0)
```

Two catches have the same tag. Two active bindings have the same
name. The inner escape should find the inner catch. Then the inner
binding should go away, exposing the 2 in the outer cell. Finally
that binding goes away, exposing the 0 we started with.

Run `sbcl --script tests/target.lisp`. The [comparison program](../tests/target.lisp)
runs the saved file through our reader and evaluator first. It then
reads and evaluates the trusted original with SBCL. The two runs
share symbol identities and use independent function and variable
bindings. We compare the exact list with an expected answer and run
seven further calls, collecting **all** their results.

## A change to make yourself

Copy the program to `work/simplify.lisp`. Add `(* 0 x)` and `(* x 0)`
as rewrite rules. For our little algebra the leaves stand for integers.
Decide how many rewrites `(* 0 (+ 2 3))` costs before you start editing.

Adding a clause to `combine` costs two. By the time it sees the zero,
`walk` has already folded the sum. Adding a check for a literal zero
in `walk` **before** recursing costs one. Try both with budget 1.
Now try `(* (+ 0 0) (+ 2 3))`. There is a third possible policy in
which we inspect the left result before we decide to visit the right
child. Write a test that distinguishes all three policies.

We have written a tree walker whose choice of evaluation order is
visible to its caller. Our implementation of Common Lisp is also a
tree walker. When we replace it with an instruction stream, which
of these choices do we have to preserve? Run the old interpreter
inside the new one with `sbcl --script run.lisp cl < examples/tower.lisp`.
We have two very different programs ready for the next implementation.

[Next · Where were we?](14-bytecode.md)
