# 37. Hand the rest to the program

In Chapter 36 the evaluator could look at the continuation
after every step. The program being evaluated couldn't get
at it at all. Suppose we let a program ask for it, put it in
a variable and use it wherever it could use a procedure of
one argument. We already know what the argument means. It's
the answer the continuation has been waiting for.

We'll spell the request `call/cc`. We give it a procedure,
and it calls our procedure with the saved continuation. That
accounts for the `lambda` and the name `out` in the example
below. The interesting question is what happens to the work
we were in the middle of when we supplied that answer.

```lisp
(+ 2 (call/cc (lambda (out) (* 100 (out 40)))))
; cek => 42
```

If `out` were the identity function, we'd get 4,002. What would
it have to be in order to get 42?

Draw the continuation just before we apply `call/cc`. We've
already computed 2. We're waiting for the second argument to
addition. Now draw the continuation at the call to `out`. We've
computed 100. We're waiting for the second argument to
multiplication. Underneath that, the addition is still waiting.

```text
At capture       K = add 2, then finish
At invocation    J = multiply by 100, then K
```

Calling `out` with 40 delivers 40 to `K`. We abandon `J`.
Multiplication never gets its second operand. There is no return
from `out` back into that multiplication.

## Two clauses in the applicator

`call/cc` is short for *call with current continuation*. We'll
use the single-value case of [Scheme's control operations](https://people.csail.mit.edu/jaffer/r5rs/Control-features.html).
Install a private marker in the initial environment under the
name `call/cc`. We look it up in the same way we look up `car`.

```lisp
(let ((capture call/cc))
  (let ((call/cc +))
    (capture (lambda (leave) (leave (call/cc 19 23))))))
; cek => 42
```

The [CPS applicator](../src/cps.lisp) already receives `fn`,
`args` and `k`. Add two cases before the ordinary procedure cases.

```lisp
((eq fn :call/cc)
 (later #'cps-invoke (only-argument args) (list (save-k :cps k)) k))
((saved-k-p fn)
 (later (checked-k fn :cps) (only-argument args)))
```

The first clause uses `k` **twice**. The receiver gets it
wrapped as a guest value. The receiver also gets it as its
ordinary continuation. This second use matters even when the
receiver never calls its argument.

```lisp
(+ 2 (call/cc (lambda (unused) 40)))
; cek => 42
```

In the second clause the current `k` has disappeared from the
right-hand side. Every argument to `out` was evaluated in the
usual way. It's what we do *after* evaluating it that has changed.

The wrapper distinguishes saved continuations from primitives.
The latter can also be host functions. `only-argument` enforces
our single-value convention on both capture and invocation.

## Translate those clauses

In [cek-application](../src/cek.lisp), the object we save is the
current list of records. We can save the pointer. None of our
transitions overwrites a continuation record. With no dynamic
extents to cross, `jump-cek` reduces to

```lisp
(give m value (checked-k saved :cek))
```

Try implementing just this version first. Tell the workbench
`(practice :cek 37)`. The `; cek =>` programs run on both new
evaluators in the reference suite. They use operations that the
original Chapter 3 evaluator didn't have.

## Lab · Go somewhere other than the exit

Our first example let us get out of a multiplication. It
would be easy to conclude that we've spent two chapters
implementing `return-from` again. Try capturing a continuation
while the evaluator is deciding *which function to call*.
What would you have to hand it to get an addition?

```lisp
((call/cc (lambda (choose) (choose +))) 20 22)
; cek => 42
```

Find the `:operator` record. Which expressions are waiting in
it? Now invoke a continuation that expects a truth value.

```lisp
(if (call/cc (lambda (answer) (answer nil) t))
    (car 17)
    42)
; cek => 42
```

Finally, make the target a pending assignment.

```lisp
(let ((n 0))
  (setq n (call/cc (lambda (write) (+ 8 (write 42)))))
  n)
; cek => 42
```

Run any of these with `sbcl --script run.lisp cps` and again
with `sbcl --script run.lisp cek`, giving it the form on standard
input. The two saved representations are different. A continuation
made by one evaluator belongs to that evaluator.

So far each use of `call/cc` could tempt us into thinking we've
invented another spelling of an early return. Next let's wait
until the receiver has finished, and then call its argument.

[Next · Return again](38-again.md)
