# 65. Asking the caller's environment

Let's take the question of who supplied a name back to our
Common Lisp evaluator. This time I'd like to write a macro
that reports what another macro would do. Think of a little
debugging aid you could wrap around a troublesome call.

In Chapter 8 we could get away with looking in the session's
macro table. We were rather spoiled. We had only one table
worth looking in.

What does `(price)` expand into? If you're about to say
“Show me the definition of `price`,” which one should I
show you?

```lisp
(defmacro price () 10)
(defmacro show-one (form &environment env)
  (list 'quote (macroexpand-1 form env)))
(list (show-one (price))
      (macrolet ((price () 20))
        (list (show-one (price))
              (flet ((price () 30))
                (list (show-one (price)) (price))))))
; macros => (10 (20 ((PRICE) 30)))
```

Run the program with `cl`, then `vm`. The innermost
`show-one` reports the unchanged form. Calling that form
produces 30. A local function can hide a macro, just as a
local macro can hide a function.

## Whose environment?

The parameter named `env` receives a description of the
caller's expansion environment. Drop the second argument
to `macroexpand-1` and try again. The lookup now goes to
the global macro table each time.

This is a different use of an environment from Chapter 63.
We're asking a question about the caller's syntax. The tree
returned by a Common Lisp macro still contains ordinary
symbols. Giving the transformer an `&environment` parameter
doesn't change the binding rules for the tree it returns.

Open [expansion.lisp](../src/expansion.lisp).
`parse-transformer` turns `&whole` and `&environment` into
extra required parameters. `apply-transformer` supplies those
arguments before the unevaluated operands. For the interpreter
the environment is a scope. For the compiler it's a layout.
We give guest programs operations on this object. They
shouldn't save it for later or assume it contains the values
of variables at run time.

For [macrolet](https://www.lispworks.com/documentation/HyperSpec/Body/s_flet_.htm)
build the transformers in the outer environment and extend
the operator bindings for the body. Look up an operator
*once*. If the nearest entry is a function, the macro
search ends there. Don't continue looking for a macro
with the same name.

## An expression in a variable's clothing

Up to now we've asked whether a *call* needs expanding.
Suppose I want to give a short name to an expression and
have it run afresh every time I use the name. A `let` would
run it once. A local function would make me write parentheses.
Let's see how much work a bare name can do.

```lisp
(let ((n 0))
  (symbol-macrolet ((tick (setq n (+ n 1))))
    (list tick tick (let ((tick 40)) tick) tick)))
; macros => (1 2 40 3)
```

If `tick` had been a variable initialized by that expression,
what list would we have got? A [symbol macro](https://www.lispworks.com/documentation/HyperSpec/Body/s_symbol.htm)
gives us an expansion each time we use the name. Put its
entry on the variable side of the environment. An ordinary
`let` or parameter can then hide it.

```lisp
(macrolet ((peek-form (x &environment e)
             (list 'quote (macroexpand-1 x e))))
  (symbol-macrolet ((amount (+ 20 22)))
    (list (peek-form amount)
          (let ((amount 7)) (peek-form amount)))))
; macros => ((+ 20 22) AMOUNT)
```

## An expansion that can decline

We can do the arithmetic in `(step-up 6)` while compiling.
In `(step-up n)` we may have to wait until the program runs.
I'd like to offer the compiler the first opportunity without
taking away the function it needs for the second. And we'd
better be sure it's *our* `step-up` before we fold anything.

```lisp
(defun step-up (x) (+ x 1))
(define-compiler-macro step-up (&whole original x)
  (if (integerp x) (+ x 1) original))
(let ((n 41))
  (list (step-up 6) (step-up n)
        (flet ((step-up (x) (* 2 x))) (step-up 4))))
; macros => (7 42 8)
```

Here the function already works. The
[compiler macro](https://www.lispworks.com/documentation/HyperSpec/Body/m_define.htm)
offers to do the arithmetic early for literal integers.
Returning the very same form tells the compiler to go ahead
with the call. A freshly copied list that looks just like
the original would invite another attempt.

The answers alone can't tell us whether the compiler used
the shortcut. At a **host** REPL loaded with `load.lisp` try
the following.

```lisp
(in-package :building-lisps)
(defparameter *s* (new-vm-session))
(vm-source "(defun step-up (x) (+ x 1))
            (define-compiler-macro step-up (&whole original x)
              (if (integerp x) (+ x 1) original))" *s*)
(listing (compile-one "(step-up 41)" *s*))
(listing (compile-one "(step-up (+ 40 1))" *s*))
```

I get `CONST` and `RETURN` for the first call. The second
still contains calls. This compiler sees the list `(+ 40 1)`
before it has compiled the operands.

## Lab · One step or several?

Define `a` to expand to `(b)` and `b` to expand to 42.
Compare `macroexpand-1` with `macroexpand` on `(a)` and
`(list (a))`. Does either function descend into the argument
of `list`? Find the code in [compile-call](../src/compiler.lisp)
that eventually gets around to that argument.

Finally, make `amount` a symbol macro for `(car cell)`.
What should `(setq amount 42)` do? We need a language for
describing locations as well as values.

[Next · Five values for one place](66-places.md)
