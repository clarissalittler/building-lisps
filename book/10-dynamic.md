# 10. Who set the budget?

Here's a job for the next four chapters. Take the expression
`(+ (* 1 x) (* 2 3))` and simplify it as far as we can without
knowing the value of `x`. We can get rid of the multiplication
by 1. We can multiply 2 by 3. That leaves `(+ x 6)`.

Now suppose I've paid for just one change. Which change do I
get? How will I find out what you spent? And if you discover
halfway through a very large expression that I'm out of money,
how will you stop?

We'll give each of those problems a little room. This chapter
is about keeping the accounts. To begin with we'll dispense
with the algebra and just spend some money.

Suppose `spend` subtracts one from the budget. We could
write `(spend budget)` and pass the result along to the
next call. We'll do something very like that at
the end of the book. But picture a tree walker that delegates
to a dozen little functions, three of which sometimes spend a
unit. We'd have to teach the nine intermediaries about budgets
just so they could get the information to the other three.

Let's try giving `spend` no arguments at all. I'll set aside
three units for a small job in the middle of a larger one.
Which account should the second call debit?

```lisp
(defparameter *budget* 10)
(defun spend () (setq *budget* (- *budget* 1)))
(list (spend)
      (let ((*budget* 3)) (spend))
      *budget*)
; cl => (9 2 9)
```

A few chapters ago we deliberately broke our interpreter and got
dynamic scope. Here we are implementing it again, this time on
purpose and for selected variables. It's rather convenient to give a
whole computation a temporary budget without changing the parameter
list of every function that might spend some of it.

Rename every occurrence of `*budget*` to `budget`. Predict the new
result. The stars are a very good convention. The interpreter has no
opinion about them. It's `defparameter` that changes the binding rule.

The interesting call above is the second `(spend)`. The source
of `spend` sits outside the `let`. The *call* sits inside.
In Chapter 3 we quite deliberately arranged for the source
to win that argument. We still want that behavior for ordinary
variables. What we're adding is a way to say, for a particular
name, “Ask the computation I'm taking part in.”

## Separate the three questions

1. Is this occurrence of a name a lexical or a special reference?
2. If special, which binding of that name is currently active?
3. Does that binding have a value?

The [session](../src/state.lisp) has an association list named
`specials`. An entry establishes a global special proclamation and
holds the global value. Use a private marker for a binding with no
value. Here is a test that fails if you use `nil` for that marker.

```lisp
(defvar *found* nil)
(defvar *found* (car 17))
*found*
; cl => NIL
```

`defvar` evaluates its initializer only if the variable is unbound.
`defparameter` evaluates it every time. Try the same two forms with
`defparameter`. Then try `(defvar *vacancy*)` followed by a reference
to `*vacancy*`. The declaration succeeds and the reference fails.
Compare [the two definition operators](https://www.lispworks.com/documentation/HyperSpec/Body/m_defpar.htm).

## Give the running computation a stack

Add a list of pairs called `*dynamic*`. Put the most recent binding at
the front. A special lookup searches that list and then the session's
global special cells. `setq` must update the very cell lookup would
have selected. Work through the opening example, drawing the cells
after each operation.

| Moment | Dynamic bindings | Global cell |
| --- | --- | --- |
| Before the first call | empty | 10 |
| After the first call | empty | 9 |
| Inside the let | 3 | 9 |
| After the second decrement | 2 | 9 |
| After leaving the let | empty | 9 |

At entry to a binding construct, surround your work with the host
expression `(let ((*dynamic* *dynamic*)) ...)`. This odd-looking
thing saves the old head of the list. A push changes the inner host
binding. Leaving the form restores the old head, even if we leave
abruptly. Existing pairs are still shared and can be assigned to.

The explicit list is guest state. We're borrowing the host's
save-and-restore discipline. In particular, **never copy the current
dynamic stack into a procedure**.

```lisp
(defparameter *size* 7)
(let ((f (let ((*size* 22)) (lambda () *size*))))
  (list (funcall f) (let ((*size* 42)) (funcall f))))
; cl => (7 42)
```

## One word with two jobs

A local `special` declaration can affect a binding, a reference or
both. In this experiment the reader function has a free reference.
No global proclamation has been made.

```lisp
(flet ((look () (declare (special colour)) colour))
  (let ((colour 'red))
    (declare (special colour))
    (let ((colour 'green))
      (list colour (look)))))
; cl => (GREEN RED)
```

The first declaration tells `look` how to find `colour`. The second
makes the binding of `red` dynamic. The `green` binding has no
declaration of its own. It shadows the outer declaration lexically.

In `bind-variable`, push the actual special cell on the dynamic stack
and put a marker in the lexical scope for that name. A lookup that
sees the marker consults the current stack. A fresh lexical binding
can hide the marker just like any other binding. For a free declaration
`declared-scope` installs only the marker. The [standard special declaration](https://www.lispworks.com/documentation/HyperSpec/Body/d_specia.htm)
gives some particularly good tests for choosing between these two jobs.

## Lab · A subtle way to break let

In Chapter 2 we kept the initializers of a `let` from
seeing one another's bindings by handing each the same
environment. We've acquired a second place to look for
values since then. Does the old precaution still suffice?

```lisp
(defparameter *amount* 10)
(list (let ((*amount* 20) (old *amount*)) old)
      (let* ((*amount* 20) (old *amount*)) old))
; cl => (10 20)
```

Deliberately install each new dynamic binding as soon as its initializer
returns. You should get `(20 20)` even if you carefully pass the **old
lexical scope** to every initializer. The lookup for `old`'s initializer
walks a different list.

In `eval-let` accumulate pending pairs for `let`, then install them
once every initializer is done. For `let*` install each immediately.
Compare the two branches in [state.lisp](../src/state.lisp). Finally,
replace the initializer for `old` with `(setq *amount* 17)` in each
case. Return `*amount*` from each body and inspect its global value
afterwards. You should see 20, then 17, with 17 left in the global cell.

[Next · How many answers did we get?](11-values.md)
