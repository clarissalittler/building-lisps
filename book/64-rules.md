# 64. Patterns that remember bindings

Go back to `add-credit` in Chapter 63. I wrote `(second form)`
to get the caller's argument. Then I had to wrap it in a
syntactic closure to remind the expander that I'd got it from
the caller. It seems a pity to have to tell it twice.

Let's write down a sample call with a hole named `x` and
next to it the expression we'd like in return. Every place
we put `x` in that expression should get the caller's piece
of syntax, complete with its surroundings. Read the line
beginning `((_ x)` as that pair of instructions.

```lisp
(let ((credit (lambda (x) (+ x 1))))
  (let-syntax
      ((add-credit
         (syntax-rules ()
           ((_ x) (let ((tmp 39)) (credit (+ tmp x)))))))
    (let ((credit (lambda (x) (+ x 100))) (tmp 2))
      (add-credit tmp))))
; syntax => 42
```

```sh
sbcl --script run.lisp expand < examples/hygiene.lisp
sbcl --script run.lisp expand < examples/sealed.lisp
```

Compare the output character by character. The same renamed
program comes out of both expanders. They differ in who had
to decide which identifiers to protect.

Suppose you and I agree that the author of the macro is
responsible for the names they write and the caller is
responsible for the names they supply. In the procedural
version we had to remember that agreement while writing
every call to `list`. Forget a single wrapper and the
program still looked like a perfectly good macro.

The rule gives the expander a chance to keep the agreement
for us. Look at the template and underline the pieces that
came through the pattern. Here we underline just the final
`x`. We've identified the entire contribution of the caller
without ever having to inspect what they supplied.

## Two origins

In the pattern `(_ x)`, skip the operator and bind `x` to
the next piece of syntax. We haven't evaluated that expression.
In fact we don't yet know whether it's a legal expression.

In the template look up every identifier in the pattern
bindings. An entry for `x` gives us the original input, with
its identity intact. Every other identifier gets the mark
supplied by Chapter 63's `introducer`. This includes `let`,
`tmp`, `credit` and `+`. The introduced `let` can bind the
introduced `tmp`. The occurrence supplied for `x` has its
own history.

The [Scheme report](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-6.html)
describes a considerably richer `syntax-rules`. We'll work
with proper lists, ordered clauses, literals and one level of
trailing repetition. Our guest spells sequencing `progn`
and uses `nil` for false.

## Literals ask a binding question

Sometimes an argument is a word in the little language a
macro defines. I'd like `otherwise` to introduce a default
case. But what if you have a perfectly good variable named
`otherwise` and want to pass it to me? Both calls below
have exactly the same letters between their parentheses.

```lisp
(let-syntax
    ((route (syntax-rules (otherwise)
              ((_ otherwise) 'default)
              ((_ x) 'ordinary))))
  (list (route otherwise)
        (let ((otherwise 42)) (route otherwise))))
; syntax => (DEFAULT ORDINARY)
```

Both calls have identical text. The first `otherwise` is
unbound, just like the literal in the definition. The second
is a local variable. Compare their meanings in the definition
and use environments. Comparing printed names would make the
second answer wrong.

In [rule-match](../src/rules.lisp) return a success flag as
well as the bindings. The first rule here succeeds without
binding a single variable. Using the empty binding list to
signal failure would skip precisely that rule.

## Zero is a number of matches

A macro that accepts a whole body has to match more than
one form. In Chapter 9 we even allowed `(when t)` with no
body at all. Let's see whether a pattern can do that.
Read the dots as “as many of the preceding piece as fit.”

```lisp
(let-syntax
    ((bundle (syntax-rules ()
               ((_ x ...) (list x ...)))))
  (list (bundle) (bundle 1 2 3)))
; syntax => (NIL (1 2 3))
```

The reader recognizes `...` as a token in the `syntax` and
`expand` commands. The ordinary dotted-pair reader still
insists on a single dot.

Before matching a rule, walk the pattern and record each
variable and whether it repeats. That gives us a place for
`x` even if the first call supplies no arguments. Collect the
matches in order. In `rule-template` the repeated fragment
uses one element from each participating collection at a time.

Try repeating an entire pair instead of a single identifier.

```lisp
(let-syntax
    ((bind (syntax-rules ()
             ((_ ((name value) ...) body)
              (let ((name value) ...) body)))))
  (bind ((left 19) (right 23)) (+ left right)))
; syntax => 42
```

Make two columns on paper. Put `left` and `right` in the
first, 19 and 23 in the second. Read a row at a time to
manufacture the binding list. Who supplied the names of
these binders? Why should they be able to bind references
inside `body`?

## Lab · A choice about power

Implement `with-result` from Chapter 62 as a rule. Now try
implementing `with-it` by writing `it` directly in the
template. Give the caller an existing `it` with value 7.
Predict the answer before expanding the program.

Try a pattern with two separate repeated lists, one of
names and one of values. Give them different lengths.
[The tests](../tests/macro-tests.lisp) check that we
diagnose this case. Sketch a representation that would
let us handle lists of rows of different lengths with
*nested* ellipses. Which part of our vector representation
would have to change?

A pattern language can spare us a good deal of bookkeeping.
Sometimes, though, what we need to know is whether a
particular expression is itself a macro call in the caller's
environment. Let's take that question back to Common Lisp.

[Next · Asking the caller's environment](65-environments.md)
