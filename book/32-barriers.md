# 32. The last call still has obligations

What happens if we turn the last call in every function into a
tail call? Here's a small program to try on the resulting machine.

```lisp
(defun send-it () (throw 'mail 42))
(defun receive-it () (catch 'mail (send-it)))
(receive-it)
; opt => 42
```

We could easily end up with an unbound catch tag. It doesn't matter
that `receive-it` had no arithmetic left to do. It was also offering
a way out to any procedure it called.

Try replacing the body of `send-it` with the number 42.
All of a sudden the optimization appears to work. In both
versions there was somebody ready to receive 42 on an ordinary
return. Only one version asked whether anybody was still
listening for `mail`.

So there are two questions to ask at a call site. Would we
pass the result straight on? And is the caller providing
anything to the callee for the duration of the call? In
Chapter 10 we made a point of letting code several calls
away take advantage of just such an arrangement.

## Two instructions spelled LEAVE

Look at `compile-block-body` and the `catch` case in
[compiler.lisp](../src/compiler.lisp). Both emit `LEAVE`.
Only the former records its byte offset in `chunk-leaves`,
along with the local slot that holds the block's token.

A procedure written in another file can throw to `mail`. No
occurrence of `mail` in our current chunk could tell us otherwise.
For a lexical block we can ask a more precise question. Does any
nested procedure have access to this particular exit?

```lisp
(defun invoke-it (fn) (funcall fn) 99)
(defun outside ()
  (block done
    (invoke-it (lambda () (return-from done 42)))))
(outside)
; opt => 42
```

`invoke-it` has work to do after `funcall`. Under ordinary
circumstances it would discard the answer and return 99. Yet
`outside` had better get 42.

The [block's name has lexical scope and its exit has dynamic extent](https://www.lispworks.com/documentation/HyperSpec/Body/s_block.htm).
The nested lambda picked up the token through an `ESCAPE` address.
Our first pass has therefore marked the slot for boxing. When
`tail-drops` encounters a `LEAVE` with that slot in its notes,
it refuses the transformation. The block record remains available.

Try moving the `return-from` into the body of `outside` itself, in
a branch before the call. Now nobody else has the token. Once we've
chosen the branch containing the call and finished its arguments,
we can discard this particular exit.

## Sometimes the work is quite explicit

```lisp
(let ((log nil))
  (flet ((answer () (values 40 2)))
    (list (multiple-value-list
           (unwind-protect (answer)
             (setq log (cons 'finished log))))
          log)))
; opt => ((40 2) (FINISHED))
```

The instruction after the call to `answer` is `FINISH`. The
machine must save the results and run the
[cleanup forms](https://www.lispworks.com/documentation/HyperSpec/Body/s_unwind.htm).
A call at the end of the cleanup would have `RESUME` waiting for
it. Neither is on the list of instructions `tail-drops` may cross.

Put a call to a tail-recursive countdown *inside* the protected
form. There's one cleanup to run. How many return records do
the calls **within** the countdown have to add? The protected
caller can stay where it is while all those calls share the same
way back.

## A binding we can take with us

It would be a shame to give up whenever we see a temporary
binding. Suppose I ask for a page printed in blue. The printer
has to see blue while it works, and the next customer should
get the usual black. Can we keep the choice of ink for exactly
that long without keeping the whole call to `print-in`?

```lisp
(defparameter *ink* 'black)
(defun read-ink () *ink*)
(defun print-in (color)
  (let ((*ink* color))
    (read-ink)))
(list (print-in 'blue) *ink*)
; opt => (BLUE BLACK)
```

To optimize the call to `read-ink` we have to preserve the blue
binding. To get the second element of the list right we have to
lose it again. Where is the black binding?

Here it's in the session. If the caller had installed a third
color, its saved registers would have its own dynamic list.
Give the callee the *current* list. Returning directly to the
older caller restores that caller's registers, including its
dynamic environment. Now we know why `tail-drops` is allowed
to go past `UNBIND`.

There is a space problem left. Suppose every call rebinds the
same special. The dynamic list can grow by one per step even if
our control stack is perfectly flat.

```lisp
(defparameter *depth-now* 0)
(defun dive (n)
  (if (= n 0) *depth-now*
      (let ((*depth-now* (+ *depth-now* 1)))
        (dive (- n 1)))))
(list (dive 8) *depth-now*)
; opt => (8 0)
```

## Lab · Which copy is safe?

In [enter-flat](../src/flat.lisp), look at `remove-duplicates`.
The head of the list holds the innermost binding. Try both values
of `:from-end` on the following host data.

```lisp
(remove-duplicates '((ink . blue) (size . 12) (ink . red))
                   :key #'car :from-end t)
```

Keep the first binding for each name. Keep the **actual cells**.
If an assignment changes the current binding, a suspended caller
sharing that binding must see the change. And leave its list
structure alone. A destructive change could remove the very
binding we expect to find on return.

[Next · A hundred thousand handoffs](33-relay.md)
