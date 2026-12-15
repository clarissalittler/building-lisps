# 44. A conversation in two directions

I'd like a computation that hands me 10, sits quietly while
I think about it and then accepts 20 as the answer to the
very expression that handed me 10.

```lisp
(let ((talk (coroutine
              (lambda (x)
                (let ((reply (emit (+ x 1))))
                  (+ reply (emit (* 2 reply))))))))
  (list (talk 9) (talk 20) (talk 22) (talk 0)))
; tasks => ((YIELD 10) (YIELD 40) (DONE 42) (CLOSED))
```

Take a pencil and cover up the first `emit`, leaving a hole
in the initializer of `reply`. The 10 went *out* through that
hole. What will come back in? We won't find out until the
second call to `talk`. That call supplies 20, so we bind
`reply` to 20 and get as far as `(+ 20 (emit 40))`.

At this point there's a different hole. We've computed the
20 on the left of the addition. The call `(talk 22)` fills
the hole on the right and the computation finishes. The 40
we saw a moment ago has taken no part in the addition. It
was a message to the caller. If you got 60 on your first
attempt, see which direction you were sending the 40.

Run `sbcl --script run.lisp tasks < examples/dialogue.lisp`.
The new `tasks` command starts the same evaluator with a few
guest definitions loaded. Open [coroutines.lisp](../lib/coroutines.lisp).
The [loader](../src/task-library.lisp) reads a list of name
and initializer pairs. It evaluates each initializer in the
environment established by its predecessors.

## Let the resumption escape

`emit` performs an operation named `emit`. Write a handler
whose operation clause returns both the emitted value and
the resumption. Tag the answer so we can distinguish a
suspension from a normal return.

```lisp
(let ((packet
        (handle 'emit
          (lambda () (+ 20 (perform 'emit 10)))
          (lambda (x k) (list 'yield x k))
          (lambda (x) (list 'done x)))))
  (list (car packet) (car (cdr packet))
        ((car (cdr (cdr packet))) 22)))
; effects => (YIELD 10 (DONE 42))
```

When we supply 22 to the saved segment it returns to the
addition of 20. The finishing procedure is there too. That's
where the `done` comes from.

Now hide the resumption in a cell inside `coroutine` and
return a procedure of one argument. Here is the protocol
used by the [dialogue](../examples/dialogue.lisp).

| State on entry | What to do with the input |
| --- | --- |
| `new` | Give it to the body under the handler |
| `yield` | Give it to the saved resumption |
| `running` | Report `(busy)` |
| `done` | Report `(closed)` |

Before running user code, take the old resumption out of its
cell and mark the coroutine running. When the call comes back,
read the tag. Only a yield hands us another resumption to save.
We're using a reusable segment once per suspension. That's a
choice made by this library. It matters when the computation
has side effects.

## What happens on the way out?

There's a small ambiguity in the word “suspend.” While
you're considering my question, am I still inside the
computation that asked it? Let's put a `dynamic-wind` around
just the asking and read the log once before we reply and
once afterwards.

```lisp
(let ((log nil))
  (let ((c (coroutine
             (lambda (x)
               (dynamic-wind
                 (lambda () (setq log (cons 'in log)))
                 (lambda () (emit x))
                 (lambda () (setq log (cons 'out log))))))))
    (list (c 10) log (c 42) log)))
; tasks => ((YIELD 10) (OUT IN) (DONE 42) (OUT IN OUT IN))
```

The first suspension has to leave a dynamic extent. In
[cut-segment](../src/effects.lisp) we collect one pair of
hooks for every `:depart` we pass before finding the handler.
We ask Chapter 39's `cross-winds` to arrange the exits before
the clause runs. A `:respond` frame keeps the procedure and
arguments ready while the exits happen.

Resuming under another caller should install these hooks
above the caller's *current* path. Copying the entire original
path would drag in extents outside the handler. See the
[change-of-parent test](../tests/effect-tests.lisp) for a
case that distinguishes these two implementations. We retain
Chapter 39's restriction on transfers into or out of the
boundary procedures themselves.

## Lab · One solution at a time

In Chapter 43, put `(emit (list x y))` in place of the
successful pair and run the search inside a coroutine. Finish
the coroutine body with `'exhausted` after the handler returns.
Use the `tasks` command. Supply `nil` on every call.

Predict the first three yields. Before the second, how much of
the search has happened? Notice that `emit` has to get past
the `choose` prompt. On the way back, that inner handler must
still know how to interpret the next choice.

Check your prediction against [the worked search](../examples/one-at-a-time.lisp).

```sh
sbcl --script run.lisp tasks < examples/one-at-a-time.lisp
```

The first call has tried three pairs when it stops at `(1 3)`.
Two more attempts get us to `(2 2)`. The fourth call still
has work to do. Which two pairs remain after `(3 1)`?

[Next · Whose turn is it?](45-scheduler.md)
