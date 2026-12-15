# 4. A second place to look

I have a fairly ordinary habit of calling a list `list`. Here's
a program in which I'd like to use that name twice. The first
`list` in the body should make a list. The second should give
me the value to put in it.

```lisp
(let ((list 7)) (list list))
; two => (7)
```

Try following this through Chapter 3's evaluator. The binding
does its job rather thoroughly. It supplies 7 both times we
ask for `list`, and very shortly we find ourselves trying to
call 7.

Common Lisp lets me use that variable name and still call
the function. I'd like to know exactly what it costs to get
that convenience. [Our scope experiment](../examples/scope.lisp)
stores a function in `f` and calls it with `(f 2)`. Run it
with yesterday's rules, `one`, and today's, `two`.

```sh
sbcl --script run.lisp one < examples/scope.lisp
sbcl --script run.lisp two < examples/scope.lisp
```

The second run reports an unbound `F`. The file contains a `let` binding
for `f`, in plain sight. In fact, if you look up that variable, you'll
find a perfectly good closure. The failing lookup asked a different
question.

To see both kinds of binding being made, we'll use `flet`.
Read it for now as the counterpart of `let` that gives local
names to functions. Here we give a name to a function of one
argument and then use the same name for an integer.

```lisp
(flet ((tag (x) (list 'fn x)))
  (let ((tag 7))
    (list tag (tag tag))))
; two => (7 (FN 7))
```

Circle each occurrence of `tag` that denotes a function. The first
introduces one. The one just after the parenthesis in `(tag tag)` calls
it. All the others introduce or refer to the variable. This is the
distinction we mean by *Lisp-2*. Common Lisp has additional namespaces
for things such as block names. The number two answers a fairly
specific question.

## Split the evaluator

Make a copy of [one.lisp](../src/one.lisp)'s evaluator in your work file.
Leave the structure definition alone. Start with `(defun my-two (form) ...)`,
an entry point that
initializes `vars` to `nil` and `funcs` to `(primitives)`. Pass both
to the recursive evaluator. Give yourself three local functions with
`labels` as in [two.lisp](../src/two.lisp).

| Local function | Responsibility |
| --- | --- |
| `(evaluate form vars funcs)` | Decide what kind of form this is |
| `(body-value body vars funcs)` | Evaluate a sequence in one pair of environments |
| `(invoke fn &rest values)` | Call an object on already evaluated arguments |

Carry both environments through `if` and `progn`. A plain variable,
a `setq` target and a `let` binding concern `vars`. At a lambda save
**both** environments in `(close-over params body vars funcs)`.
At a call extend the saved variables with the parameters and use
the saved function environment unchanged.

Now change just the operator rule. When `op` is a symbol in an ordinary
call, look it up in `funcs`. When it's a literal lambda expression,
construct a closure. Reject other shapes. For example, the operator in
`((if t #'+ #'-) 7 3)` is a list beginning with `if`, so our Lisp-2
rejects the call. Both of these are fine.

```lisp
((lambda (x) (* x x)) 7)
; two => 49
```

```lisp
(let ((square 9)) (+ square 1))
; two => 10
```

See [conses as forms](https://www.lispworks.com/documentation/HyperSpec/Body/03_abab.htm)
for the Common Lisp rule. Our implementation dispatches on a fixed set
of special names. The standard also accounts for macro bindings.

Now we have a perfectly good way to *store* the function in
`examples/scope.lisp` and no way to get the ordinary call rule
to use it. We could have the rule try `funcs` first and fall
back to `vars` on failure. Imagine adding a function named `f`
to a working program. Every existing call through a variable
named `f` might silently change its mind about whom to call.
I'll pay a few extra characters to be able to say which lookup
I have in mind.

## Move between the two namespaces

Put a function into a variable. We need a way to ask explicitly for the
function named `+`. That's `(function +)`, which our reader already
knows how to spell `#'+`. Reuse the operator resolver for `function`.
It handles named functions and literal lambda expressions.

```lisp
(let ((op (if t #'+ #'-)))
  (funcall op 20 22))
; two => 42
```

Here `funcall` is a function. We evaluate `op` exactly as we would
evaluate the first argument to `list`. Once we have the object, the
work is almost done. Install `invoke` itself in the global function
table under `funcall`. A call to `funcall` will enter `invoke` once
to call the primitive and again to call its first argument.

Go back to the scorekeeper. Leave the `let` alone and change
just the call.

```lisp
(let ((f (lambda (x) (+ x 1))))
  (funcall f 41))
; two => 42
```

This time the operator rule looks up `funcall` in `funcs`.
By the time we get to `f` we're evaluating an argument, so we
look in `vars`. Try removing `funcall`. Can you stop in your
evaluator at the point where it asks the wrong table for `f`?

```lisp
(funcall #'funcall #'+ 19 23)
; two => 42
```

Trace that last example. The first `invoke` receives the host function
implementing `invoke`, a second copy of that function as an argument,
the host addition function and two integers. The second invocation
peels off one layer. The third applies addition.

Common Lisp also accepts a symbol as a function designator. In this
case `funcall` looks in the **global** function environment. Keep a
reference to `globals` in the host `let` surrounding your local functions.

```lisp
(funcall 'car '(a b))
; two => A
```

An ordinary `(lambda (...) ...)` in value position is shorthand in
Common Lisp for `(function (lambda (...) ...))`. We handle it directly
until we have macros. Compare [`function`](https://www.lispworks.com/documentation/HyperSpec/Body/s_fn.htm),
[`lambda`](https://www.lispworks.com/documentation/HyperSpec/Body/m_lambda.htm)
and [`funcall`](https://www.lispworks.com/documentation/HyperSpec/Body/f_funcal.htm).
They solve three different problems.

## Is there a function here yet?

Implement `flet`. Each definition has a name, a parameter list and a
body. Build its closure in the current environments. Extend `funcs`
with the resulting pairs. Evaluate the enclosing body using the new
function environment.

```lisp
(flet ((bump (n) (+ n 1)))
  (flet ((bump (n) (* 2 (bump n))))
    (bump 20)))
; two => 42
```

The call inside the second definition sees the *outer* function.
The final call sees the inner one. If the inner definition could
see itself, we'd run out of stack before we got around to multiplying.

Change the final call to `(funcall #'bump 20)` and then to
`(funcall 'bump 20)`. The first still gives 42. The second has no
global function named `bump`. The difference between the two quotes
has become observable.

Now we want recursion. With `labels`, every definition can see itself
and all its siblings. You need the extended environment to make the
closures, and you need the closures to make the extended environment.
This is a surprisingly good use for a handful of empty cons cells.

1. Collect the names. Allocate a fresh binding for each, temporarily
   filled with `nil`.
2. Call this extended environment `inner`. Build the closures saving
   `inner` for `labels` or the original `funcs` for `flet`.
3. Fill the existing bindings. Only then run the enclosing body in `inner`.

Imagine making `even-step` first. At that instant the slot for
`odd-step` is empty. Is that a problem? Making a closure stores
the body for later. Only *running* the body can demand the
other function. By then we will have filled both slots.
If you ever find yourself adding an exception to lookup for
“the function I'm currently defining,” try drawing these two
bindings first. Neither one has to be special.

The decisive expression in `local-functions` is this one.

```lisp
(setf (cdr (binding name inner))
      (close-over params body vars (if recursive-p inner funcs)))
```

Replacing a pair by pushing a new one onto `inner` here would leave
previously built closures pointing at the temporary bindings. Draw the
cycle from a binding through its closure back to the list containing
the binding. That cycle is why we gave closures a short printer.

```lisp
(labels ((even-step (n) (if (= n 0) t (odd-step (- n 1))))
         (odd-step (n) (if (= n 0) nil (even-step (- n 1)))))
  (list (even-step 10) (odd-step 10) (odd-step 7)))
; two => (T NIL T)
```

## Lab · Take recursion home with you

Make a local recursive function and return it from the `labels` form.
Call it only after leaving that form. Try to arrange for an incorrect
implementation that uses the caller's function environment to return a
plausible *wrong number* instead of reporting a missing name.

```lisp
(let ((countdown
        (labels ((step-down (n)
                   (if (= n 0) 0 (+ 1 (step-down (- n 1))))))
          #'step-down)))
  (flet ((step-down (n) (+ n 100)))
    (funcall countdown 3)))
; two => 3
```

The first call goes through the variable `countdown`. If you restore
the wrong function environment on entry, its recursive call lands in
the new `step-down` with argument 2. The answer becomes 103.
Lexical scope is doing exactly the job it did for `x` in Chapter 3,
this time for a function name.

Read the [standard scopes of `flet` and `labels`](https://www.lispworks.com/documentation/HyperSpec/Body/s_flet_.htm).
We've omitted declarations, documentation strings and implicit named
blocks. Our `setq` also handles just [one pair](https://www.lispworks.com/documentation/HyperSpec/Body/s_setq.htm).
Those are real limits on what you can copy from a Common Lisp program.

[Next · One more Lisp than we started with](05-tower.md)
