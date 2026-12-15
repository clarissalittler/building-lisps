# 7. Did you mean nil?

I have a roll of numbered tickets. Unless you tell me otherwise
I'll print yours on blue paper. You can also ask for plain paper,
which we'll represent by `nil`. At the end of the day I'd like
to know how often people actually asked for blue.

That gives us three orders to get right. Leave the colour out,
ask for plain paper, and ask for blue. In the definition below,
`&optional` says the caller may omit the colour. The next two
pieces of the specification tell us what to use in that case
and where to record whether the caller made a choice.

```lisp
(defun take-ticket (n &optional (colour 'blue supplied))
  (list n colour supplied))
(list (take-ticket 1) (take-ticket 2 nil) (take-ticket 3 'blue))
; cl => ((1 BLUE NIL) (2 NIL T) (3 BLUE T))
```

Look just at the colours on tickets 1 and 3. You can't reconstruct
the third column from them. By the time you've assigned a value to a
parameter, you may have thrown away information the program needs.

The old `extend` checked two lengths and zipped two lists. We still
use it for local function names. Calling a procedure now involves a
small program of its own.

Follow ticket 2 as far as the point just before we bind
`colour`. The caller has evaluated its operands and handed us
`(2 NIL)`. We've taken the 2 off the front to bind `n`. That
leaves `(NIL)`. On ticket 1 we'd have `()` at the same point.
Draw both lists as conses if the difference is hard to see.

A particularly tempting piece of code here is `(if (car args) ...)`.
Both lists have the same car. What we want to know is whether
we still own a cons. We can answer that question once, save
the answer for `supplied` and then decide how to get a colour.
That last step may mean running quite a bit of arbitrary guest
code. It would be nice to have worked out in advance where to
find it.

## Compile the parameter list once

Take a sheet of paper and divide it into required parameters, optional
parameters and a space for a single rest name. Sort the following
lambda list into those groups.

```lisp
(a &optional (b (+ a 1) got-b) (c (list b got-b)) &rest others)
```

The optional entries should be `(B (+ A 1) GOT-B)` and
`(C (LIST B GOT-B) NIL)`. Save those expressions as data. You can't
possibly evaluate the first default while you're defining the function.
You haven't even met `a`.

Implement `parse-parameters` as a walk that starts in required mode.
`&optional` switches mode. `&rest` consumes one name and ends the
list. Normalize a bare optional name `x` to `(x nil nil)`. Reject
repeated names, including a supplied-p name used again as an ordinary
parameter. Try `(a &rest)` and `(a &optional (b 0 a))` before
comparing with [arguments.lisp](../src/arguments.lisp).

The parsed shape belongs to the procedure. The changing list of
arguments belongs to one call.

## Run that little program

For each required parameter, complain if the argument list is empty.
Otherwise pop a value and bind it. For each optional entry, work out
whether there is a cons left. Here is the part worth getting exactly
right. `add` extends the current scope and makes that extension visible
to subsequent defaults.

```lisp
(let ((present (consp args)))
  (add name (if present (pop args) (interpret default scope)))
  (when flag (add flag present)))
```

Testing `(car args)` would confuse `(nil)` with `()`. Testing
`(consp args)` after the pop would claim that the last argument
wasn't supplied. Finish by binding the rest name to the remaining
list, or rejecting leftover arguments when there's no rest name.

```lisp
(defun report (a &optional (b (+ a 1) got-b)
                          (c (list b got-b)) &rest others)
  (list a b c others))
(list (report 4) (report 4 nil) (report 4 5 6 7 8))
; cl => ((4 5 (5 NIL) NIL) (4 NIL (NIL T) NIL) (4 5 6 (7 8)))
```

Walk through the second call. The default for `b` never runs. The
default for `c` sees both the explicit `nil` and the true supplied-p
flag. If you computed all defaults in the saved definition scope, this
would be a rather brief experiment.

Compare that with the first call. Bind `a` to 4. Now the
expression `(+ a 1)` makes sense and gives us 5. Bind `b` to
5 and `got-b` to `nil`. *Now* the default for `c` can see
both names and produce `(5 NIL)`. By the time we get to `others` there are no
arguments left. In Chapter 2 we went to some trouble to keep
the initializers of a `let` from seeing one another's bindings.
Doing that here would break the very first default.

## Force the mistake to be observable

Suppose computing the default actually issued a ticket. If we
issued it and then threw it away whenever the caller supplied
a value, all our tests of the returned colour might still pass.
Let's count the tickets and see whether any go missing.

```lisp
(let ((calls 0))
  (flet ((probe (&optional (x (setq calls (+ calls 1)) given))
           (list x given calls)))
    (list (probe nil) (probe) (probe 9))))
; cl => ((NIL T 0) (1 NIL 1) (9 T 1))
```

Change your binder so it computes the default before checking
`present`. The explicit arguments still have the right values. Only
the counter gives you away. Use the [ordinary lambda list rules](https://www.lispworks.com/documentation/HyperSpec/Body/03_da.htm)
to design a fourth call where a default itself returns a function.

## Who evaluates the arguments to apply?

With `&rest` we've learned how to gather arguments into a
list. Now suppose somebody has given us the list and we
want to make a call. We have to decide whether its elements
are expressions to run or values ready to hand over. Let's
include one element that would give us 42 if we ran it.

```lisp
(defun pack (a b &rest tail) (list a b tail))
(apply #'pack 'first '(second (+ 19 23) last))
; cl => (FIRST SECOND ((+ 19 23) LAST))
```

The third element of the result still contains a little addition
problem. A tempting implementation builds a new call form and gives it
back to `interpret`. Try that on paper. Even `FIRST` will become an
unbound variable.

`apply` receives a function designator followed by values. Split the
last list off the argument sequence, append it to the preceding values
and give the result directly to `invoke`. The host `apply` in
`apply-guest` spreads arguments for our own dispatcher. It can't
call a guest procedure record itself. Compare [the standard apply operation](https://www.lispworks.com/documentation/HyperSpec/Body/f_apply.htm).

## Lab · A scope in the middle

Finish the Chapter 2 `let*` exercise, this time with multiple body
forms and bare bindings. Support multiple pairs in `setq` too. Each
assignment must be visible when you evaluate the next right-hand side.

```lisp
(let* ((x 40)
       (old (lambda () x))
       (x 1)
       y)
  (setq x (+ x 1) y (+ x (funcall old)))
  (list (funcall old) x y))
; cl => (40 2 42)
```

If `old` sees 2, inspect the thing you saved in the closure. Imagine
a single scope object whose variable list you keep replacing as each
binding comes in. A closure with a pointer to that object can see names
introduced *after* the closure was created.

The [worked implementation](../src/state.lisp) copies a small scope
header for each binding. It shares the old pairs. This gives us both
properties we need. Later shadowing is invisible to an earlier closure,
and assignment to an existing shared cell remains visible. Try moving
`old` below the second binding of `x`. The last list should become
`(2 2 4)`.

[Next · Giving the evaluator another form](08-macros.md)
