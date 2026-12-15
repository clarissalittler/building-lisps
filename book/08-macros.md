# 8. Giving the evaluator another form

Write a function that evaluates its second argument only if its first
is false. We tried a version of this in Chapter 2. It went poorly.

Here's a different job for a function. Hand it the two pieces of source
and ask it to construct an `if`. We already know how to evaluate one
of those.

```lisp
(defmacro if-not (test action)
  (list 'if test nil action))
(multiple-value-list (macroexpand-1 '(if-not ready (start-engine))))
; cl => ((IF READY NIL (START-ENGINE)) T)
```

Neither `ready` nor `start-engine` has a definition. We have
successfully used both in a computation. Have a look at where the
quote is, then try removing it.

## Find the fork in the evaluator

In [interpreter.lisp](../src/interpreter.lisp), find the call to
`(mapcar #'ev args)`. That's the last possible moment to intervene.
If a macro owns this operator name, pass the unprocessed cdr to the
parameter binder. Its entries are already the values we want the
expander's parameters to have. Use the ordinary procedure machinery to
evaluate the macro body.

Follow `expand-once` in [expansion.lisp](../src/expansion.lisp).
For now, give it a call with no local operator and follow the search
of `session-macros`. The other cases will earn their keep in
[Chapter 65](65-environments.md).

There are two environments in play here.

1. The expander runs with its own definition scope extended by its
   parameters. Here `action` is bound to the list `(START-ENGINE)`.
2. The result of the expander goes back to the evaluator in the
   **caller's** scope. Any reference to `ready` in that result has
   to make sense there.

```lisp
(defmacro if-not (test action)
  (list 'if test nil action))
(let ((ready nil) (amount 21))
  (if-not ready (+ amount amount)))
; cl => 42
```

Stop once in each of those environments. In the macro body,
the variable `test` has the symbol `READY` for its value. Does
that mean the test succeeded? Symbols other than `nil` are true,
so the answer would be yes if we tested it *here*. Fortunately
all we're doing with it is putting it in a list.

We return `(IF READY NIL (+ AMOUNT AMOUNT))`. This time
`ready` is a variable reference in the surrounding `let`.
Its value is `nil`. We do the addition. Moving the decision
from the generated `if` into the macro body would have
changed the answer without changing either binding.

Suppose the expansion is just `nil`. That's a perfectly good
way to say “do nothing and return false.” How will the evaluator
tell the difference between a macro that said that and a failed
search for a macro? In one case we can throw the whole call
away. In the other we still owe somebody a function call.

Make `expand-once` return two host values, the replacement and a
flag. On a miss return the original and false. Don't use the
replacement itself as the flag.

```lisp
(defmacro forget (form) nil)
(list (multiple-value-list (macroexpand-1 '(forget (car 17))))
      (multiple-value-list (macroexpand-1 '(+ 1 2))))
; cl => ((NIL T) ((+ 1 2) NIL))
```

For a real call, check the local function environment first. A local
function of the same name hides the global macro. For an explicit
guest call of `macroexpand-1` we support the default global environment.
We'll learn how to pass a caller's environment explicitly in
[Chapter 65](65-environments.md).

The [standard macroexpansion operation](https://www.lispworks.com/documentation/HyperSpec/Body/f_mexp_.htm)
distinguishes expanding once from repeatedly expanding the result.
Our evaluator simply re-enters `interpret` on the replacement. A macro
that expands to a call to itself with the same arguments makes a
spectacularly ineffective base case.

## A notation for building trees

In [Chapter 13](13-simplifier.md) we'll write a program that
simplifies arithmetic expressions. To keep it from getting
carried away we'll give it a limit on the number of changes
it can make. We'd like to be able to write something like
`(with-rewrite-limit 10 ...)` and put as much code as we please
in place of the dots. Our macro will have to fit all that code
inside a new piece of source. Backquote lets us write that tree with
holes. Start with these three experiments.

```lisp
(let ((x '(b c)))
  (list `(a x d) `(a ,x d) `(a ,@x d)))
; cl => ((A X D) (A (B C) D) (A B C D))
```

The first `x` is a symbol. The second contributes one object. The last
contributes the elements of that object. If you're implementing this,
write `template-code` first and worry about the punctuation afterwards.

Read a comma expression into a pair of a private marker and a
form. Use a second marker for splicing. In [the reader](../src/reader.lisp)
both markers are uninterned symbols so even a guest that can
spell keywords in Chapter 48 can't manufacture one. Walk the template
using these rules, in order.

| Input | Code to produce |
| --- | --- |
| An atom | Quote it |
| A comma marker | Return its form |
| A splice marker on its own | Signal an error |
| A pair whose car is a splice marker | Append its form to the translated cdr |
| Any other pair | Cons the translations of the car and cdr |

For `(a ,x ,@ys)` inside backquote you should get the equivalent of
`(cons 'a (cons x (append ys 'nil)))`. Inspect the first value of
``(read-next "`(a ,x ,@ys)")`` at the host prompt. Now add the three
reader cases in [reader.lisp](../src/reader.lisp). Track whether you're
reading template material so you can reject a comma in ordinary code.
We support one template level. Save [nested backquote](https://www.lispworks.com/documentation/HyperSpec/Body/02_df.htm)
for an extension.

The two translations happen at different times. Reading the macro
definition constructs code that builds lists. Calling the macro
executes that code to produce more guest code.

## Lab · A remarkably unlucky choice of name

We'd like a macro that evaluates a form once, returns its value when
true, and otherwise runs a sequence of fallback forms. Give the macro
a flat parameter list with `&body`. Our binder handles it like `&rest`,
only for macro definitions.

```lisp
(defmacro or-else (form &body fallback)
  `(let ((tmp ,form))
     (if tmp tmp (progn ,@fallback))))
(let ((tmp 42))
  (or-else nil tmp))
; cl => NIL
```

Expand the call with pencil and paper. Which binding supplies the
value of that last `tmp`? The generated `let` has captured a reference
from the caller. Renaming the temporary to `the-user-will-never-type-this`
turns it into a wager.

Make one fresh uninterned symbol per expansion. Insert that *same*
object at the binding and both references.

```lisp
(defmacro or-else (form &body fallback)
  (let ((tmp (gensym)))
    `(let ((,tmp ,form))
       (if ,tmp ,tmp (progn ,@fallback)))))
(let ((tmp 42))
  (or-else nil tmp))
; cl => 42
```

Calling `gensym` separately at all three sites would give you three
different names. Compare the two expansions with `macroexpand-1`.
For an additional experiment bind a caller variable named `g0` and
use `(gensym 0)` to force the same spelling. The guest's `eq` still
distinguishes them.

Our [defmacro](https://www.lispworks.com/documentation/HyperSpec/Body/m_defmac.htm)
subset accepts flat lambda lists. Expansion happens when the evaluator
reaches a call. Don't rely on how often an expander runs in a Common
Lisp compiler. That question will come back when we start compiling.

[Next · How little needs to be primitive?](09-library.md)
