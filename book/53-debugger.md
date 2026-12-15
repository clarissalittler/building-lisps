# 53. A debugger of our own

Our simplifier has finished one multiplication. It's about
to replace another with 6. I'd like to have a look around
before paying for it.

Start a fresh session.

```sh
sbcl --script run.lisp debug target/recover.lisp
```

At `cl>` enter the following form. In the offline book, try
the same conversation below. Each button shows the response
from a recorded run of our debugger.

```lisp
; debugger lab
(trial '(+ (* 1 x) (* 2 3)) 1)
```

You should see a new prompt.

```text
Stopped at #<BUDGET-EMPTY NODE=(* 2 3) PROPOSAL=6>
Commands  where  bindings  restarts  quit
Restarts
  (ADD-BUDGET N)
  (RETURN-PARTIAL)
  (ABANDON)
debug>
```

Leave the program stopped for a minute. Who is waiting
for an answer from `walk`? How many times has `changed`
been called? How many calls to `changed` are *still active*?

The prompt is a fairly audacious thing to put in the
middle of `error`. We're going to read another expression
while the evaluator is still busy evaluating the last one.
What if we simply ran the ordinary REPL here?

Look back at `top-level`. Its job is to give each new
computation a fresh start. Right now a fresh start would
be a disaster. We want precisely the dynamic bindings,
handlers and restarts of the call we've interrupted.
We'll leave that call in progress and run a much smaller
loop that can ask it questions and choose one of the
offers it has already made.

## Two views of the same instant

Enter `where`. We keep a list of guest procedure names and
the arguments they received. The most recent call comes first.

```text
0  (ASK (* 2 3) 6)
1  (CHANGED (* 2 3) 6)
2  (COMBINE * 2 3)
3  (WALK (* 2 3))
4  (WALK (+ (* 1 X) (* 2 3)))
5  (RECOVER-TREE (+ (* 1 X) (* 2 3)) 1)
6  (TRIAL (+ (* 1 X) (* 2 3)) 1)
```

The left child has already returned. Its call to `changed`
is gone. The root is waiting for the second child so that
it can call `combine` with the two answers. There's only
one active call to `combine`.

Now enter `bindings`. The dynamic binding of `*remaining*`
is 0. The binding of `*visited*` still contains the left
child. You may see `#1=` before the right product and `#1#`
in the root where that same object appears again. The host
printer is showing shared structure. Our reader doesn't
accept this notation.

## Make a decision

Type `(add-budget 1)`, including the parentheses. At `cl>`
repeat the original `trial` and this time choose
`(return-partial)`. Repeat once more with `(abandon)`.
Compare the first element of each answer.

| Command | Answer and change count or status |
| --- | --- |
| `(add-budget 1)` | `((+ X 6) 2)` |
| `(return-partial)` | `((+ X (* 2 3)) 1)` |
| `(abandon)` | `(NIL ABANDONED)` |

All three logs agree. Repeating the *trial* starts a new
walk. Invoking the restart does no such thing.

## Build the prompt

Start in [guest-error](../src/conditions.lisp). If control
comes back from `notify-guest`, call the debugger **there**.
Catching an error at the outer REPL would be too late.
By then `ask`, its bindings and its restarts would be gone.

In [call-procedure](../src/arguments.lisp), bind a new head
onto `*guest-calls*` for the duration of a call when debugging
is enabled. This gives us the arguments on entry. A later
assignment to a parameter won't change its entry in this
list. We haven't built an inspector for arbitrary lexical
variables.

The [command loop](../src/debugger.lisp) reads one line at a
time. `restarts` lists the choices again, with required
parameters for guest procedures. A list names a restart and
supplies **literal data**. In particular, `(add-budget (+ 1 1))`
hands the restart a list. If you meant two, type 2.

Catch errors while parsing and checking a command. Leave
that handler before invoking the restart. Try `(add-budget)`
and then `(add-budget 1)`. An arity mistake should leave you
at the same stop. Use `quit` to abandon the current evaluation
without a guest result and Ctrl-D at `cl>` to leave the REPL.

## Lab · Let the program decide first

I've been sitting at the keyboard approving individual
rewrites. I'd like the program to approve a few of the
obvious ones on my behalf. Give it permission to pay for a
proposed 4, then run out of money twice. Which proposal
should I see when the debugger finally asks me?

```lisp
(handler-bind
    ((budget-empty
       (lambda (c)
         (when (eql (proposed-value c) 4)
           (invoke-restart 'add-budget 1)))))
  (trial '(+ (* 1 4) (* 2 3)) 0))
```

Paste the form into the running debug session. The first
repair happens without our help. What is the first proposal
we see at the debugger? Give it one more rewrite. Which
operation brings us back? Check the answer with this policy
that always contributes one.

```lisp
; preload target/recover.lisp
(handler-bind
    ((budget-empty
       (lambda (c)
         (when (typep c 'budget-empty)
           (invoke-restart 'add-budget 1)))))
  (multiple-value-list (recover-tree '(+ (* 1 4) (* 2 3)) 0)))
; conditions => (10 3)
```

We started by making a small object system just large
enough to describe a problem. What if `stuck-node` could
work on several kinds of object? What if the best method
for simplifying a tree depended on both the tree and the
strategy we wanted to use?

Save the two data items you just inspected, the node and
the proposed replacement. In [Chapter 75](75-guest-eval.md) we'll
give those to an evaluator with no condition system of its own.
Which of today's decisions could it make?

[Next · One name, two readers](54-classes.md)
