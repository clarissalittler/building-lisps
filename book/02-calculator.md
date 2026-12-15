# 2. The argument we didn't evaluate

```lisp
(if nil (car 17) (+ 19 23))
; calc => 42
```

If your calculator complains that 17 isn't a list, it has done too much
work. Our job in this chapter is to work out how little it can get away
with.

Start `sbcl --load workbench.lisp`, enter `(in-package :building-lisps)`
and put the following in `work/my.lisp`. Use `(reload)` after each edit.
Keep `calculate` available for comparison. All the examples marked
`calc` go through `read-one` before they reach it.

## A calculator in six lines

```lisp
(defun my-calc (form)
  (if (integerp form)
      form
      (let ((fn (lookup (car form) (primitives)))
            (args (mapcar #'my-calc (cdr form))))
        (apply fn args))))
```

Try `(my-calc (read-one "(* (+ 2 3) (- 10 4))"))`. Stop at the call to
`apply` in the outer invocation. At that point you have three useful
objects.

| Host expression | Object |
| --- | --- |
| `(cdr form)` | the two-element list `((+ 2 3) (- 10 4))` |
| `args` | the two-element list `(5 6)` |
| `fn` | the host function for multiplication |

`apply` supplies the elements of that last argument list as separate
arguments. `(funcall fn args)` would pass one list to multiplication.
If you want to remember the difference, make that edit once.

[The primitive table](../src/core.lisp) is an association list of names
and host functions. It makes a small, explicit decision about what we
borrow. Guest `+` gets the host's integer arithmetic. A guest list
beginning with `delete-file` gets a failed lookup. We don't ask the
host to resolve arbitrary function names.

## The failed experiment

Temporarily replace `(primitives)` in your lookup with
`(acons 'if (lambda (p a b) (if p a b)) (primitives))`. Now try `(if 0 42 (car 17))`. Both 0 and 42
are already legal calculator inputs. What is the first expression that
signals an error? Would swapping the order of the two branches in your
*host function* avoid it?

The recursive `mapcar` reaches `(car 17)` while it is building `args`.
We haven't called the host function yet. No change to its body can help.

Move the decision up one level. Give the evaluator the following cases,
in this order.

1. An integer, `t` or `nil` evaluates to itself. Use `literal-p`.
2. A remaining symbol will name a variable. For now signal an error.
3. Destructure a compound form into `op` and `args`. Look at `op`
   **before** mapping the evaluator over anything.

For `quote` return the single argument untouched. For `if` evaluate the
test, then exactly one branch. Default an omitted alternative to `nil`.
For everything else keep the old call rule. Try these before looking at
the solution.

```lisp
(list '(+ 20 22) (+ 20 22))
; calc => ((+ 20 22) 42)
```

```lisp
(if 0 7 missing)
; calc => 7
```

```lisp
(if nil 7)
; calc => NIL
```

Only `nil` counts as false here. We chose this early to line up with
Common Lisp. A Lisp-family language could quite reasonably choose a
distinct false object. If we did, how many uses of host `if` in this
program would need attention?

Here's the middle of the worked evaluator. `ev` is a local function
which will evaluate a subform in the current environment.

```lisp
(case op
  (quote (destructuring-bind (x) args x))
  (if (destructuring-bind (test yes &optional no) args
        (if (ev test) (ev yes) (ev no))))
  (otherwise
   (apply (lookup op (primitives)) (mapcar #'ev args))))
```

The first `if` in that clause is a key in a host `case`. The second is
a host special operator. The guest `if` is the symbol we found in the
input list. It takes very little time for these to start looking alike.

## Giving a name to a value

Implement `let` with one body form and bindings of the shape `(name init)`.
First change your function's parameters to `(form &optional env)`.
Wrap its body in `(flet ((ev (part) (my-calc part env))) ...)`.
Replace the error in your symbol case with `(lookup form env)`.

An environment is a list of pairs. Look up a name by finding the first
pair with that car. To shadow a name, put a fresh pair in front.

```text
outer   ──────────────▶ ((X . 10))
                          ▲
inner   ──▶ ((X . 20) . ──┘)
```

The diagram elides a layer of conses. The outer list is the tail of the
inner list. When the recursive call using `inner` returns, we're still
holding `outer`, so there is nothing to undo.

Try writing `lookup`. Check these two cases by hand.

```lisp
(lookup 'x '((x . nil)))
(lookup 'y '((x . nil)))
```

Both can produce `nil` if you write `(cdr (assoc name env))`. The
difference is visible one step earlier. `assoc` returns a pair for
`x` and `nil` for `y`. Check for absence **before** taking the cdr.
Keep the function that returns the whole pair. We'll need it next chapter.

```lisp
(defun binding (name env)
  (or (assoc name env) (error "Unbound name ~S" name)))

(defun lookup (name env)
  (cdr (binding name env)))
```

## When does the new name become visible?

Write down the answer before you run this.

```lisp
(let ((x 10))
  (let ((x 20) (y x))
    (list x y)))
; calc => (20 10)
```

If you got `(20 20)`, keep that code. You've done much of the work for
`let*`. For `let` we evaluate the initializers left to right in the old
environment, then introduce all the bindings. “Parallel” here describes
the scope of the names. You don't need threads.

In the inner `let`, collect the names `(X Y)`. Map `ev` over `(20 X)`
to obtain `(20 10)`. Pair them up and extend the old environment. The
order of the new pairs is immaterial because we reject duplicate names.
Use [`let-env` and `extend`](../src/core.lisp) for this step. The one
recursive call that mustn't use `ev` is the call on the body.

```lisp
(let (destructuring-bind (specs body) args
       (my-calc body (let-env specs #'ev env))))
```

That's a `case` clause. The complete [calculator](../src/calc.lisp)
fits on one screen. Compare it to your version, particularly the
arguments to the recursive calls.

## Lab · Add `let*` without adding a new binding operation

Rewrite a `let*` with two bindings into two nested `let` forms. Generalize
to zero or more bindings. Your result should handle this repeated name.

```lisp
(let ((x 10))
  (let ((x (+ x 1)))
    (let ((x (* x 2))) x)))
; calc => 22
```

A solution is to construct the innermost list last in the recursive
descent. The base case is just the body in this one-body language.

```lisp
(defun nest-lets (specs body)
  (if (endp specs)
      body
      (list 'let (list (first specs)) (nest-lets (rest specs) body))))
```

Add `(let* (destructuring-bind (specs body) args (ev (nest-lets specs body))))`
to your `case`. Try `(let* () 6)` and `(let* ((x 10) (x (* x 2))) x)`.
The reference calculator deliberately stops at `let`. The interesting
thing about your extension is that it produces more guest source for
an evaluator you already had. Save it for the chapter on macros.

See the HyperSpec on [`let` and `let*`](https://www.lispworks.com/documentation/HyperSpec/Body/s_let_l.htm)
and [function forms](https://www.lispworks.com/documentation/HyperSpec/Body/03_ababc.htm).
Read the examples with declarations as a list of obligations we're postponing.

[Next · What survives a function call?](03-closures.md)
