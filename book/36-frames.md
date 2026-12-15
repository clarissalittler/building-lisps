# 36. Five lambdas become a machine

Stop the evaluator from Chapter 35 just after it has computed
the 2 in `(+ 1 (* 2 3))`. I'd like to ask it what it has left
to do. It can give me a function. If I call that function I'll
find out what happens next, at the expense of having gone
ahead and done it.

I'd rather be able to look. Somewhere in that function it says
we've still got to evaluate 3. Can we get the evaluator to
leave that information out where we can read it?

Find all the places where we make a new continuation in
[cps.lisp](../src/cps.lisp). Ignore the syntax case named
`lambda`. That one constructs a guest procedure. We're looking
for the host functions we hand to `cps-eval`.

I get five. What if we gave each one a name, saved its free
variables in a record and wrote a single function that knew
how to call all five?

Why should five be enough? Surely there are more than five
possible things to do with the answer to a Lisp expression.

Go back to a conditional. Two tests might be sitting in
completely different programs. What we do with either answer
has the same shape. Choose one of two forms and evaluate it
in the environment we set aside. The forms and the environment
can vary without limit. The instructions for choosing can
be written down once.

This is the same separation of code from captured data that
we used for guest closures. We get an extra advantage this time.
We're the authors of the evaluator. We can see every place
in its source that makes one of these functions, even though
we have no idea how many a guest program will need.

## Do one by hand

Take the conditional from Chapter 35. Here's the function we
used to create.

```lisp
(lambda (v) (later #'cps-eval (if v yes no) env k))
```

Make its environment explicit. Give it the tag `:branch`.
We could have written `(list :branch yes no env k)`. Each
continuation we've found has an older continuation to go back
to, so let's store that last field in the same place every time.

```lisp
(cons (list :branch yes no env) k)
```

Now the car is the next instruction to carry out when we have
a value. The cdr tells us where to send the answer. Calling the
continuation with `v` amounts to inspecting the tag, binding the
free variables from the fields and executing the old lambda body.

| Tag | Fields, apart from the older continuation | What to do with the incoming value |
| --- | --- | --- |
| `:branch` | Two arms, environment | Pick an arm |
| `:assign` | Binding cell | Store it and deliver it |
| `:sequence` | Remaining forms, environment | Discard it and start the next form |
| `:operator` | Arguments, environment | Use it as the procedure |
| `:argument` | Procedure, remaining forms, reversed prefix, environment | Extend the prefix |
| Empty stack | None | Finish |

In the argument case we saved `(cdr remaining)` directly. The
old lambda had captured `remaining` and taken its cdr later.
Can this make a difference in our language?

This transformation is called *defunctionalization*. We know
the finite set of ways the evaluator builds continuations.
Their environments can take on indefinitely many different
values. Danvy and Nielsen's [Defunctionalization at Work](https://www.brics.dk/RS/01/23/BRICS-RS-01-23.pdf)
develops the idea on several other programs. We've applied it
to the continuations. Our primitive table still contains host
functions.

## Replace the driver

Look at the calls requested through `later`. Classify them into
three jobs. Evaluate a form. Give a continuation a value. Apply
a procedure to values. Make one more state for the final answer.

```text
EVAL   expression   environment   k
GIVE   value                      k
APPLY  procedure    arguments     k
DONE   value
```

One mutable register set holds the current job. The stack of
continuation records stays intact as we change which record
we're pointing at. We can replace a request to evaluate an
expression by writing `:eval`, the expression, the environment
and the continuation into the registers. Then go around the
loop again.

This is a CEK machine. The letters stand for control, environment
and continuation. Our version includes an argument register for
calls with multiple operands. Find `continue-cek` in
[cek.lisp](../src/cek.lisp). Compare its five cases line by line
with the lambdas you found. The `otherwise` clause can wait until
Chapter 39.

## Stop just before the multiplication

```lisp
(+ 1 (* 2 3))
; cps => 7
```

We can stop the machine just before it multiplies. Try this
in the host workbench.

```lisp
(let ((m (start-cek (read-one "(+ 1 (* 2 3))"))))
  (dotimes (i 12) (cek-step m))
  (list (cek-mode m) (cek-args m) (mapcar #'car (cek-k m))
        (run-cek m) (cek-steps m)))
```

My answer is `(:APPLY (2 3) (:ARGUMENT) 7 16)`.
At step 12 the one waiting record holds the procedure for
addition and a reversed prefix of `(1)`. Step 13 has the
value 6. Step 14 has the procedure for addition and the arguments
`(1 6)`. Step 15 delivers 7 to an empty stack. Step 16 is done.

## Lab · Find the tail call

Chapter 31's compiler had to look ahead in the instructions
to see whether a call could inherit its caller's return
address. Here we can look directly at what the caller has
left to do. What should happen to the length of that list
as the number counts down?

```lisp
(let ((down nil))
  (setq down (lambda (n) (if (= n 0) 0 (down (- n 1)))))
  (down 100))
; cps => 0
```

Change the recursive arm to `(+ 1 (down (- n 1)))`. The answer
becomes 100. Predict the difference in peak continuation depth.
Measure it by passing a second argument to `run-cek`, a host
function of one machine. Keep the largest `(length (cek-k m))`
you observe. See [control-depth](../tests/control-tests.lisp)
for a worked measurement. I get 2 and 102.

There is no tail-call pass in this evaluator. The branch frame
was already consumed when we selected the arm, the argument
frame when we assembled the arguments. The closure body gets
the continuation that remains. In Chapter 31 we had to recover
this fact by reading ahead in bytecode.

For a longer derivation going on to compiled code, see Ager,
Biernacki, Danvy and Midtgaard's [From Interpreter to Compiler and Virtual Machine](https://www.brics.dk/RS/03/14/BRICS-RS-03-14.pdf).

[Next · Hand the rest to the program](37-callcc.md)
