# 2. The argument we didn't evaluate

At the end of Chapter 1 we were holding a three-element list,
`(+ 1 2)`. If I ask you what the second element is, you'll tell
me 1. If I ask you what the list evaluates to, you'll tell me 3.
What did you do the second time that you didn't do the first?

For one thing, you took the position of `+` seriously. You treated
it as an instruction to add. Then you had to find two numbers to
add. In this case somebody had very kindly written them down for
you. In `(+ 1 (* 2 3))` you'll have to do a bit of arithmetic to
get the second one. That's enough of an idea to write most of a
calculator.

Here's the expression I'd like it to handle by the end of the
chapter. Take a moment to work out which arithmetic you did.

```lisp
(if nil (car 17) (+ 19 23))
; calc => 42
```

If your calculator complains that 17 isn't a list, it has done too much
work. Our job in this chapter is to work out how little it can get away
with.

Start `sbcl --load workbench.lisp`, enter `(in-package :building-lisps)`
and put the definitions of `my-calc` below in `work/my.lisp`, replacing
each version as we go. Use `(reload)` after each edit. Keep the worked
evaluator, `calculate`, available for comparison.

A word about where to type things. At the host prompt,
`(+ 1 2)` gives SBCL a very easy problem. If you'd like to
give *your calculator* that problem, type
`(my-calc (read-one "(+ 1 2)"))` once you've written the first
version. For a `; calc =>` example the workbench does the reading
for you. It passes the resulting object to `my-calc` when you
run `(practice :calc 2)`. Save the full set for when we get to `let`.

## How do we get the numbers?

Let's put `if` aside for a minute. Our first language has just
integers and calls. An integer is already the answer. For a call,
the first element names an operation and the remaining elements
are expressions. We'll call those expressions the *operands*.
The operation needs their *values*. In particular, we can't hand
the multiplication function the list `(+ 2 3)` and expect it to
know that we meant 5.

We seem to need a helper that takes an expression and returns
its value. If you'd like to give that helper a name and a
parameter list, I suggest `(my-calc form)`. We've just specified
the function we're in the middle of writing. The reason this
works is that each operand is a smaller expression than the one
we started with.

The workbench supplies `primitives` and `lookup`. For the moment
think of `(lookup '+ (primitives))` as the way to get hold of the
actual Common Lisp function that does addition. We'll take the
lookup apart shortly.

```lisp
(defun my-calc (form)
  (if (integerp form)
      form
      (let ((fn (lookup (car form) (primitives)))
            (args (mapcar #'my-calc (cdr form))))
        (apply fn args))))
```

Try this at the host prompt after reloading your file.

```lisp
(my-calc (read-one "(* (+ 2 3) (- 10 4))"))
```

You should get 30. Let's spend a little time on the line that
produces the argument list. `mapcar` calls its first argument
once on each element of its second argument and collects the
answers in a fresh list. The `#'` in `#'my-calc` gives it the
function to call. On our input the first call gets the whole
list `(+ 2 3)`. It gets to start at the top of `my-calc` again,
with its own value of `form`.

```text
my-calc  (* (+ 2 3) (- 10 4))
  my-calc  (+ 2 3)
    my-calc  2                    returns 2
    my-calc  3                    returns 3
  apply addition to (2 3)         returns 5
  my-calc  (- 10 4)
    my-calc  10                   returns 10
    my-calc  4                    returns 4
  apply subtraction to (10 4)     returns 6
apply multiplication to (5 6)     returns 30
```

Where did we keep the 5 while we were subtracting? In the
unfinished work of that outer `mapcar`. For now the host keeps
track of which calls are waiting for answers. When we [build our own machine](14-bytecode.md)
we'll have to find a place for the 5 ourselves.

Stop just before the outer `apply`. We can now distinguish three
objects that are very easy to confuse when reading the code.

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

There's one part of our rule we haven't had occasion to question.
We always finish evaluating **all** the operands before we let
the function have a say in the matter. For multiplication I
can't think of a particularly good objection. For `if` I can.

## The failed experiment

We already have a table of operations. If we could put `if` in
it alongside `*`, we could leave the evaluator alone. Let's give
it a function that uses the host's `if` to choose between two
answers. Try to catch the instant at which it becomes too late
to make that choice.

Temporarily replace `(primitives)` in your lookup with
the following expression. `acons` adds one binding to the front
of the table, giving the name `if` to a function of three
arguments.

```lisp
(acons 'if (lambda (p a b) (if p a b)) (primitives))
```

Reload and try `(my-calc (read-one "(if 0 42 (car 17))"))`.
I've switched the test to 0 because our first calculator
only knows how to evaluate numbers and calls. As in Common
Lisp, 0 counts as true. What is the first expression that
signals an error? Would swapping the order of the two branches in your
*host function* avoid it?

If you've been experimenting at the host prompt, compare that
call with typing `(if 0 42 (car 17))` directly into SBCL. The
host knows something about `if` that our calculator doesn't.

The recursive `mapcar` reaches `(car 17)` while it is building `args`.
We haven't called the three-argument function we just installed.
No change to its body can help.

Go back to the opening example. Halfway through evaluating it
we'd like to have these three things in hand.

| What we've got | What it is |
| --- | --- |
| `NIL` | The **value** of the test |
| `(CAR 17)` | An expression we can now discard |
| `(+ 19 23)` | An expression we still need to evaluate |

We can arrange this if we recognize the symbol `if` while we
still have the input list. A form with its own evaluation rule
is called a *special form*. We already know of another one.
The reader changed `'(+ 1 2)` into `(quote (+ 1 2))`. How many
of the operands of `quote` would you like to evaluate?

Remove the temporary entry for `if`. Give the evaluator the
following cases, in this order.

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

Notice a change of vocabulary in the next version. After
`(destructuring-bind (op &rest args) form ...)`, `op` holds the
first element and `args` holds the remaining *source expressions*.
In the six-line version we used the same name for the list of
answers. We've moved the `mapcar` far enough down that we can
still choose whether to run it.

The host form `flet` gives us a local
function named `ev`. For now `(ev x)` is just short for
`(my-calc x)`. We'll give that abbreviation a job in a minute.

```lisp
(defun my-calc (form)
  (flet ((ev (part) (my-calc part)))
    (cond ((literal-p form) form)
          ((symbolp form) (error "Unbound name ~S" form))
          (t
           (destructuring-bind (op &rest args) form
             (case op
               (quote (destructuring-bind (x) args x))
               (if (destructuring-bind (test yes &optional no) args
                     (if (ev test) (ev yes) (ev no))))
               (otherwise
                (apply (lookup op (primitives)) (mapcar #'ev args)))))))))
```

The first `if` in that clause is a key in a host `case`. The second is
a host special operator. The guest `if` is the symbol we found in the
input list. It takes very little time for these to start looking alike.

Try `(my-calc (read-one "(if nil (car 17) (+ 19 23))"))`. We call `ev` on
`nil` and get `nil`. The host's conditional now calls `ev` on
`(+ 19 23)`. That call takes the ordinary function path, so
`mapcar` builds `(19 23)` and `apply` returns 42. The list
`(car 17)` was read, allocated and handed around as part of
`args`. Nothing ever called `ev` on it.

## Giving a name to a value

I keep having to write numbers into these examples. Suppose
I'd like to calculate the area of a rectangle, and I have a
name for each of its sides.

```lisp
(let ((width 6) (height 7))
  (* width height))
; calc => 42
```

The multiplication works as before until we ask for the value
of `width`. At that point `form` is just the symbol `WIDTH`.
Look at it as hard as you like. There's no 6 in there. In a
different rectangle the very same symbol might mean 20.

We've learned something about our function's argument list.
“What is the value of this expression?” was an incomplete
question. We have to say which meanings for its names are in
effect. The collection of bindings that answers that question
is called an *environment*.

We'll represent an environment with a list of pairs. Our
rectangle needs `((WIDTH . 6) (HEIGHT . 7))`. This is the same
representation we used for `primitives`. The cdr of a pair there
was a host function. Here it happens to be an integer.
Look up a name by finding the first pair with that car.
To *shadow* a name, put a fresh pair in front. Now a search
will encounter the new binding before it sees the old one.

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

We now have two sorts of recursive call to make. Most subforms
should inherit the environment of the expression they came from.
Both operands of `*` live in the same rectangle. But to enter the
body of the `let` we have to supply the two new bindings.

Change the parameters to `(form &optional env)`. Omitting `env`
at the prompt gives us the empty list. Change the local definition to
`(ev (part) (my-calc part env))`. Now every call to `ev` passes
along the current environment.
Use `(lookup form env)` for the symbol case. Before adding `let`,
give the evaluator the bindings yourself.

```lisp
(my-calc (read-one "(* width height)")
         (list (cons (read-one "width") 6)
               (cons (read-one "height") 7)))
```

Why all the calls to `read-one`? The host prompt and the
guest reader can intern a name in different packages. Using
our reader on both sides makes sure we ask for the very
symbol we put in the table. You should get 42.

We've just done by hand the work we want `let` to do for
us. We'll start with a single body expression and require
each binding to look like `(name initializer)`. The name
tells us what goes in the car of a new pair. Evaluating the
initializer will tell us what goes in the cdr. One question
remains. Which environment do we use for that evaluation?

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

Insert that clause just before `otherwise` in the `case` and
reload. Read it from the inside out. `let-env`
receives `#'ev` so it can evaluate the initializers using the
bindings we walked in with. It returns a new list. Calling
`(ev body)` here would quietly throw away the work we just did,
since `ev` still passes the old list. That's why the full name
`my-calc` appears in this one place.

The complete [calculator](../src/calc.lisp) fits on one screen.
Compare it to your version, particularly the arguments to
the recursive calls.

As a final check, follow a name *out* of a `let` as well as into
it. Predict the second argument to `list`.

```lisp
(let ((x 10))
  (list (let ((x 20)) x) x))
; calc => (20 10)
```

When the first argument returns 20, the `mapcar` that's waiting
for it goes on to the second argument. Which `ev` did we hand
that `mapcar`? The one we made while evaluating `(list ... x)`,
where `x` is still 10. We've been using a local function that
remembers its surroundings. In the next chapter we'll let the
guest make one too.

Run `(practice :calc 2)` now. All eight examples should pass.

## Lab · Add `let*` without adding a new binding operation

Rewrite a `let*` with two bindings into two nested `let` forms. Generalize
to zero or more bindings. Your result should handle this repeated name.

```lisp
(let ((x 10))
  (let ((x (+ x 1)))
    (let ((x (* x 2))) x)))
; calc => 22
```

Take `(let* ((x 10) (y x)) y)`. Peel off the first binding
and put it in a `let` by itself. What's the body of that `let`?
We've still got a `let*` to do, with one fewer binding. The
next trip through that reasoning gives us `(let ((y x)) y)`
for the inner expression. When we run out of bindings all
that's left to put inside the last `let` is the original body.

Here's a host function that does the peeling. At what point
in its execution do we find out that `x` has the value 10?
We could have used `missing` in place of 10 and completed the
entire transformation just as successfully.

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
