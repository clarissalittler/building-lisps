# 10. Who set the budget?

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
