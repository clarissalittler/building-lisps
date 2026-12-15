# 52. Keep the work we've done

At the end of Chapter 51 we could offer to supply a missing
number. There was an awkward detail. If the repair function
just returned, we'd be back in a handler for an error. Letting
that handler return in turn would tell the system to keep
looking for help.

Let's say where we'd like to end up instead. I was adding 2
to a number when I discovered it was missing. I'd be quite
happy to abandon the attempt to obtain the number, provided
I can keep the addition. We'll put `restart-case` around
exactly the computation we're prepared to abandon.

Put your finger on the call to `error`. Where will the
number 40 first be available? Where does the addition of
2 take place?

```lisp
(define-condition need-number (error) ())
(handler-bind
    ((need-number (lambda (c)
                    (when (typep c 'need-number)
                      (invoke-restart 'supply-number 40)))))
  (+ 2 (restart-case (error 'need-number)
         (supply-number (n) n))))
; conditions => 42
```

The transfer leaves the call to `error` and the handler
invocation. It lands just outside the protected form. The
clause binds `n` to 40 and returns 40 to the pending
addition. We haven't had to rerun the code that led up to
the error.

Why put the `restart-case` *inside* the addition? Move it
out one pair of parentheses and try the experiment again.

```lisp
(define-condition need-number (error) ())
(handler-bind
    ((need-number (lambda (c)
                    (when (typep c 'need-number)
                      (invoke-restart 'supply-number 40)))))
  (restart-case (+ 2 (error 'need-number))
    (supply-number (n) n)))
; conditions => 40
```

The handler did exactly what it did before. But this time
the waiting addition was on the path we took out of the
computation. We got an answer for the whole sum where we
meant to supply an answer for one operand. When we get
back to our simplifier this pair of parentheses will decide
whether we have to walk the tree again.

## Reuse a destination

Open [eval-restart-case](../src/restarts.lisp). As in
Chapter 50, use `call-case` to make a fresh destination.
Build a guest procedure for each clause and give all the
offers from this invocation the same key. Install them
around the protected form.

In `guest-invoke-restart` check the key. If present, package
up a call to the procedure with the supplied arguments and
throw that thunk to the key. Trace the order of events with
this test of [restart-case](https://www.lispworks.com/documentation/HyperSpec/Body/m_rst_ca.htm).

```lisp
(let ((log nil))
  (restart-case
      (unwind-protect (invoke-restart 'repair 42)
        (setq log (cons 'cleaned log)))
    (repair (n)
      (list n log (find-restart 'repair) (find-restart 'skip-it)))
    (skip-it () nil)))
; conditions => (42 (CLEANED) NIL NIL)
```

All the offers from this group have gone away by the time
the clause runs. An enclosing offer of the same name would
be visible again.

## Put the boundaries in the tree

Start `sbcl --script run.lisp repl target/recover.lisp` for
the rest of the chapter. Open [recover.lisp](../target/recover.lisp) next to the
[original](../target/simplify.lisp). There are two different
answers to the question “How much of the walk do we leave?”

* `ask` offers `add-budget` and `return-partial`. Either
  choice gets us back to `changed` with both children already
  processed.
* `recover-tree` offers `abandon` around the entire walk.
  It returns two values even if we were many calls deep.

Work through `(+ (* 1 x) (* 2 3))` with one rewrite.
We have earned the right to keep the `x`. At the next
rewrite `changed` has both the current node `(* 2 3)` and
the proposed replacement `6`. Hand both to the condition.

```lisp
; preload target/recover.lisp
(handler-bind
    ((budget-empty
       (lambda (c)
         (when (eql (proposed-value c) 6)
           (invoke-restart 'add-budget 1)))))
  (trial '(+ (* 1 x) (* 2 3)) 1))
; conditions => (((+ X 6) 2) ((* 2 3) (* 1 X) (+ (* 1 X) (* 2 3))))
```

The first list holds the answer and the number of changes.
We now count changes explicitly. Subtracting the remaining
budget from the original limit would give us the wrong answer
as soon as someone contributed more.

The second list is a log of visits to non-leaves, most recent
first. We entered the root once, the left product once and
the right product once. Which of those would be duplicated
if we restarted the *entire* traversal with a budget of two?

## Lab · Stop a little earlier

So far the first multiplication has been able to finish.
Take away even that first unit. If we ask for a partial
result now, can we avoid visiting the right child altogether?
The value alone won't settle this. Check the visit log.

```lisp
; preload target/recover.lisp
(handler-bind
    ((budget-empty
       (lambda (c)
         (when (eq (car (stuck-node c)) '*)
           (invoke-restart 'return-partial)))))
  (trial '(+ (* 1 x) (* 2 3)) 0))
; conditions => (((+ (* 1 X) (* 2 3)) 0) ((* 1 X) (+ (* 1 X) (* 2 3))))
```

The right product never appears on its own in the visit
log. The `paused` flag tells `walk` to leave untouched
subtrees alone and tells `combine` to rebuild ancestors
without spending another rewrite.

Run [all three policies](../examples/recovery.lisp) on
the same input with a budget of one.

```sh
sbcl --script run.lisp repl target/recover.lisp < examples/recovery.lisp
```

What if we want to examine the proposed replacement before
deciding which policy to use? We already have the right place
to stop. All we need there is a conversation.

[Next · A debugger of our own](53-debugger.md)
