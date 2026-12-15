# 5. One more Lisp than we started with

How much of Chapter 3 can we write in the language we finished in
Chapter 4? We don't have `defun`. We can't even read a string. We do
have `labels`, and for the next few pages that's going to do a fairly
unreasonable amount of work.

We have a good test at hand. In Chapter 3 a function stored
in `f` could be called with `(f 2)`. Chapter 4 took that away.
Let's write an interpreter *in* Chapter 4's Lisp that lets
us do it again. The file below contains both the interpreter
and the program we want it to run. See if you can find where
one ends and the other begins.

```sh
sbcl --script run.lisp two < examples/tower.lisp
```

The result is 42. Here are the three programs involved.

| Level | Program | Where its variables live |
| --- | --- | --- |
| Host | SBCL running [two.lisp](../src/two.lisp) | Ordinary compiled Common Lisp bindings |
| Middle | [tower.lisp](../examples/tower.lisp) running on `two` | Our `vars` and `funcs` association lists |
| Inner | The quoted expression near the bottom of `tower.lisp` | The value of the middle program's variable `env` |

The file goes through our reader once. When the middle program
gets down to a call like `(interpret 'x env)`, the quote has
already done a great deal of useful work for us. It lets the
symbol `X` get all the way to the parameter `term` without the
middle evaluator asking for a variable named `x`. Take away
the quote and we'd have to explain to the middle evaluator
where to find that variable before we could even start the
experiment.

So the inner program starts life as an ordinary piece of data.
We get to write down its rules. We'll use integers, variables,
single-argument lambdas with one body form, and single-argument
applications. We'll supply just one initial binding.

## Build from the inside out

Copy `examples/tower.lisp` to `work/tower.lisp`, creating `work/` if
necessary. Run it by redirecting that file into `sbcl --script run.lisp two`.
Keep the `labels` scaffold and replace the body of `interpret` with
`term`. Change the quoted program at the bottom to `'17`. You should
get 17. This is the last moment at which the identity function counts
as a plausible interpreter.

Now replace the inner program with `'x` and temporarily supply
`(list (cons 'x 7))` as its environment. Integers still evaluate to
themselves. For any other atom, use `fetch`. Walk down the environment
comparing the name to the car of each binding and return the first
matching cdr.

```lisp
(labels ((fetch (name env)
           (if (null env)
               'unbound
               (if (eq name (car (car env)))
                   (cdr (car env))
                   (fetch name (cdr env))))))
  (fetch 'x '((x . 7) (x . 8))))
; two => 7
```

`unbound` is a crude diagnostic. The inner language assumes well-formed
programs with bound names. It doesn't implement error propagation. In
particular, applying the result of a failed lookup produces an error
one level out. Keep track of which evaluator is complaining.

## A closure without a structure definition

The middle language has no `defstruct`. We could represent closures as
three-element lists and write an explicit apply procedure. Try the
other possibility first. What middle-language value already knows how
to remember an environment and accept an argument?

```lisp
(let ((param (car (car (cdr term))))
      (body (car (cdr (cdr term)))))
  (lambda (arg)
    (interpret body (cons (cons param arg) env))))
```

Use this branch when the car of the term is `lambda`. Unpack the two
rather unpleasant lines by hand for `(lambda (x) x)`. The cdr of the
term is `((X) X)`. Its first element is the parameter list `(X)`.
Its second is the body `X`. We're missing `second` and `third` and
have chosen to suffer briefly.

Freeze the action at the end of that `let`. We have finished
interpreting a lambda. We haven't started interpreting its body.
Suppose the next thing the middle program does is `(funcall fn 17)`.
It binds **its own** variable `arg` to 17. The inner program
knows nothing about a variable called `arg`. It wants `x`.
The inner `cons` builds `(X . 17)` and the outer `cons` puts
that pair in front of the old bindings. Now the recursive call
to `interpret` can look up `X`. Those two calls to `cons` are
where one language's argument passing becomes another language's
environment.

The returned function closes over `param`, `body` and `env`, and has
access to the local function `interpret`. Three variable bindings and
one function binding. If you didn't save the function environment in
Chapter 4, you'll discover it here.

For an application, interpret the first and second elements in the
current environment. Use `funcall` on the resulting two values.
Try `'((lambda (x) x) 17)` first. Then restore the initial binding of
`add`. How do you give two numbers to a function of one argument?

```lisp
(let ((add (lambda (a) (lambda (b) (+ a b)))))
  (funcall (funcall add 40) 2))
; two => 42
```

The inner spelling is `((add 40) 2)`. The function returned by the
first application remembers 40. This is currying, and it saves us
from writing an argument-list processor in the middle language.

## The test that earns its keep

Restore the original inner program. To check your understanding,
run it directly on Chapter 3's evaluator with the same initial binding.

```lisp
(let ((add (lambda (a) (lambda (b) (+ a b)))))
  ((lambda (x)
     ((lambda (f)
        ((lambda (x) (f 2)) 100))
      (lambda (y) ((add x) y))))
   40))
; one => 42
```

Track the lifetime of the two bindings named `x`. The outer application
binds `x` to 40. While that binding is in scope, we make the function
of `y`. We pass it as `f`, introduce another `x` with value 100, and
call `f`. The environment extended with `y` is the one that contains
40. The other `x` is irrelevant, which is precisely why we bothered
to put it there.

Now swap the constants 40 and 100. Both ways of running the program
should give 102. Change just the inner 40 to 500. Neither result
should change. A single successful run of the original program could
have been arranged with a much shorter interpreter.

## Lab · Make the representation visible

Replace the function returned by your lambda case with
`(list 'closure param body env)`. Now your application case has two
kinds of operator to handle. The supplied `add` and its partial
applications are middle-language functions. Your new records are
lists. Here is the body of one possible dispatcher, with `fn` and
`arg` already evaluated.

```lisp
(if (atom fn)
    (funcall fn arg)
    (let ((param (car (cdr fn)))
          (body (car (cdr (cdr fn))))
          (saved (car (cdr (cdr (cdr fn))))))
      (interpret body (cons (cons param arg) saved))))
```

This relies on the limited set of callable values in this exercise.
With user-defined records or arbitrary list data you'd want a better
test. Try switching `saved` to the caller's `env`. Predict the number
before running. Then restore it and compare your two representations.

Our middle-language lambdas hid the saved environment inside an
operation. The records give us that environment as data we can inspect.
Which would you rather use if you wanted to suspend the inner program,
write it to disk and resume it tomorrow? What else would have to go
into the file if we stopped halfway through evaluating an argument?

Keep that three-field record. We'll use it again in
[Chapter 75](75-guest-eval.md), when the evaluator on the inside
has to call a macro as well as a function.

[Next · The second form in the file](06-session.md)
