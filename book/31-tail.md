# 31. Who is waiting for the answer?

Suppose I ask you for an answer and you ask a friend. When
your friend replies, all you intend to do is repeat the answer
to me. You could have given your friend my return address.

Our machine saves a return address on every ordinary call.
Call `walk` with 8. It will make eight more calls, each
with one less than the last. At zero we have nine invocations
and just one answer. How many return addresses do we need
to get that answer back to the person who asked?

```lisp
; tail lab
(labels ((walk (n)
           (if (= n 0) 42 (walk (- n 1)))))
  (walk 8))
; opt => 42
```

In the HTML edition, step down to `n = 0`. Look at the return
records. The ordinary machine has nine. The machine with the tail
pass enabled has zero. Both machines have allocated twelve objects.
If you're reading the Markdown, run `sbcl --script tools/tail-trace.lisp`.
The columns after the mode give `n`, returns, blocks, live objects
and cumulative allocations.

Imagine you're the invocation with `n = 3`. The call with `n = 2`
has just returned 42. Someone is waiting for your answer. What have
you got left to do with that 42?

Now change the selector to the other recursive branch. Here's the
whole [second program](../examples/pending.lisp).

```lisp
(labels ((walk (n)
           (if (= n 0) 34 (+ 1 (walk (- n 1))))))
  (walk 8))
; opt => 42
```

This time you owe somebody an addition. Each of eight suspended
calls has a partially evaluated `+` on its operand stack. Those
return records are doing useful work.

Try finishing the first run by hand. Write 42 on a slip of
paper and pass it up through the nine invocations. Each one
is entitled to inspect the answer. None has anything to do
with it except hand it on. If the last invocation knew where
the first one was supposed to send the answer, we could have
sent it there directly.

Try the same trick starting with 34 in the second run. Every
person you skip costs you one. The two functions look very
much alike if you count calls on the way *down*. The difference
we care about shows up on the way back.

## A call in tail position

A *continuation* tells us what to do with a result. In the first
example the continuation of the recursive call is the continuation
of the enclosing function. We can give it to the callee directly.
A chain of such calls can run in bounded control space however
long the chain gets. This is the idea behind
[proper tail recursion in Scheme](https://people.csail.mit.edu/jaffer/r5rs/Proper-tail-recursion.html).
We'll implement it for the tail contexts we can prove safe in our
Common Lisp subset. We aren't adding first-class continuations.

Run `sbcl --script run.lisp plan < examples/tail-lab.lisp`.
Look at the last four instructions of `WALK`.

```text
0075  PUSH
0078  TAIL (1 . 1)
0081  LEAVE
0084  RETURN
```

The first 1 counts arguments. The second counts block records we
can discard. Remember that every named function has an implicit
block. A version that simply stopped pushing return addresses would
still leave one block for every call to `walk`.

## Decide by looking ahead

Start one instruction beyond a `CALL`. For now, handle these cases.

* At `RETURN`, report how many block records to remove.
* At `JUMP`, continue at the destination. All the compiler's
  unconditional jumps currently go forward.
* At `LEAVE`, check the compiler's notes for an uncaptured block
  exit. If you find one, add one to your count and continue.
* At anything else, decline the rewrite.

Chapter 32 adds a case for `UNBIND` and explains the check on
`LEAVE`. In the implementation, failure is `nil` and success can
be zero. Try following the first branch of this function through
the unconditional jump at its end.

```lisp
(defun choose-call (p f g x)
  (if p (funcall f x) (funcall g x)))
(list (choose-call t (lambda (x) (+ x 1)) #'- 41)
      (choose-call nil #'+ (lambda (x) (* x 2)) 21))
; opt => (42 42)
```

To test your own walk before plugging it into the compiler, start
with the original bytecode. Run this in the host workbench and
substitute your own function for `tail-drops`.

```lisp
(let* ((top (compile-one "(labels ((walk (n)
                            (if (= n 0) 42 (walk (- n 1))))) (walk 8))"
                         (new-vm-session)))
       (body (find-if #'chunk-p (chunk-pool top))))
  (loop for pc from 0 below (here body) by 3
        when (eq :call (decode body pc))
          collect (list pc (tail-drops body (+ pc 3)))))
```

My answer is `((36 NIL) (72 NIL) (78 1))`. The comparison at 36
has a branch waiting. The subtraction at 72 has a push waiting.
Only the call at 78 can inherit the continuation. Now try it on
`choose-call`.

The function selected at run time can be somebody else's function.
Searching for calls to the function we're compiling would miss
both of these.

## Replace an activation

Read [enter-flat](../src/flat.lisp) in this order.

1. Pick up the callee's code, argument words and captured cells
   while the old frame is available.
2. For an ordinary call, save the caller. For a tail call, pop the
   certified block records. Leave the older return address alone.
3. Install the callee's registers. Reserve its frame with the
   incoming cells protected. At this point the old frame may
   already be garbage.

There is no loop back to the first instruction of the same function.
The ordinary instruction loop continues with a new set of registers.
A primitive can compute its result immediately and execute the
original epilogue. That's one reason we kept `LEAVE` and `RETURN`.

## Lab · Count the space

In the [recorder](../tools/tail-trace.lisp) we force collection
at `END-ARGS`. We've bound `n` but haven't installed this invocation's
implicit block. On the optimized path the three survivors are the
current frame, the box for `walk` and the closure in that box.

```sh
sbcl --script tools/compare.lisp examples/tail-lab.lisp examples/pending.lisp
```

The reported peaks are 1 and 17 in `TAIL` mode. Reconcile those
numbers with the last two snapshots. The [probe](../tools/probes.lisp)
measures the peak before *every* instruction. There is one more
block to install after the snapshot. Finally, change 8 to 80.
Which numbers stay put? Which ones grow even on the optimized path?

[Next · The last call still has obligations](32-barriers.md)
