# 14. Where were we?

We left a 5 lying around in Chapter 2. We were evaluating
`(* (+ 2 3) (- 10 4))`, the addition had finished, and we had to
do the subtraction before we could multiply. I asked where we
were keeping the 5 and then rather airily assigned the problem
to the implementor of `mapcar`.

I'd like to have a go at that job.

Suppose somebody gives us a machine that can do arithmetic but
has no idea how to evaluate a list. We can still get it to do
our multiplication. Give it instructions to fetch the function
for multiplication, save it, compute 5, save that too, and go
on to the subtraction. By the time we get to the `CALL` that
does the multiplication, the original source can be long gone.

There are two programs for us to write. The *compiler* walks
the source tree, writing down instructions in the order
we'll need them. The *virtual machine*, or VM, carries out
those instructions. We'll start in the middle, with an
instruction sequence somebody else has written for us. Here's
a subtraction with just enough going on that we can get it
backwards.

```lisp
; step
(- 50 8)
; vm => 42
```

Stop just before `CALL`. In the offline edition, press **Step** six
times. If you're reading the Markdown, run this instead.

```sh
sbcl --script run.lisp trace '(- 50 8)'
```

The top of the operand stack is 8. The first argument to subtraction
is 50. Write the three lines of code that get those numbers into the
right order. Hang on to them. They're the beginning of a second Lisp
implementation.

In Chapter 4 we evaluated an argument by calling a host function.
When it returned, SBCL remembered what else we had to do. We could
have stopped in the host debugger and investigated where that
information lived. Now we're going to give it an address of our own.

## Design a machine you can run with a pencil

Start with three things on your piece of paper.

* A program counter, or `pc`, containing the byte offset of the next
  instruction. Start at zero.
* A result register holding a list of the values from the last
  computation. `(42)` is one answer. `NIL` is no answers.
* A stack of operands. Put the top at the left.

Why both a result register and a stack? Imagine that `(+ 2 3)`
has just put 5 into the register. The very first instruction of
the subtraction is going to put something else there. If we
want 5 later, we'd better copy it out now. `PUSH` does that.
In fact, by looking at the stack just before the subtraction
starts we can tell there's an unfinished multiplication without
looking at the source.

How would you write down “fetch the function named `-`”?
We could give the instruction a number, but the symbol `-`
itself is a Lisp object. So is the list in a quotation,
which could be longer than the entire program. Let's keep
those objects in a table and put just the index in the
instruction. That way we can find the next instruction
without knowing a thing about the object.

We'll call the table the *constant pool*. Bundle it with a byte
vector containing the instructions, a name and a count of local
slots. That's a `chunk`. Get a listing from the reference compiler.

```sh
sbcl --script run.lisp dis '(- 50 8)'
```

```text
TOP (0 slots)
0000  03 00 00  GLOBAL -
0003  01 00 00  PUSH
0006  00 01 00  CONST 50
0009  01 00 00  PUSH
0012  00 02 00  CONST 8
0015  01 00 00  PUSH
0018  04 02 00  CALL 2
0021  05 00 00  RETURN
```

Offsets are decimal. The next three columns are hexadecimal bytes.
The first byte selects an operation. The remaining two contain an
unsigned integer, low byte first. The operation tells you what that
number means. At offset 12 the number 2 selects pool entry 2, which
holds 8. At offset 18 the number 2 counts arguments. No pool lookup.

The pool here is `#(- 50 8)`. A single pool entry can just as easily
hold a quoted tree, a lexical address or a whole other chunk. We
haven't invented a file format. The entries are still Lisp objects in
the current process.

## Assemble one yourself

At the host prompt after `sbcl --load workbench.lisp`, build the
same program without using the compiler.

```lisp
(in-package :building-lisps)
(defparameter *sample* (chunk :top))
(emit *sample* :global '-)
(emit *sample* :push)
(emit *sample* :const 50)
(emit *sample* :push)
(emit *sample* :const 8)
(emit *sample* :push)
(emit *sample* :call 2)
(emit *sample* :return)
(listing *sample*)
```

`emit` returns the starting offset. Try `(decode *sample* 12)`.
You should get `:CONST`, 8 and `:POOL`. Look at [bytecode.lisp](../src/bytecode.lisp)
and implement your own decoder before proceeding. The field is the
second byte plus 256 times the third. Try a field of 300. This is a
much better test of your decoder than any of the previous eight
instructions.

Now run the program one instruction at a time.

```lisp
(defparameter *m* (start-machine *sample* (new-vm-session)))
(dotimes (i 6) (vm-step *m*))
(describe-step *m*)
(vm-step *m*)
(machine-done *m*)
(run-machine *m*)
```

`describe-step` shows the state **before** the next instruction.
`vm-step` returns the list of results **after** executing one.
Immediately after the call the answer is there, but `machine-done`
is still false. We have yet to execute `RETURN`.

## Find the 5

Here's [the calculator's multiplication](02-calculator.md)
again. This time we can stop the machine between the addition
and the subtraction.

```lisp
; step
(* (+ 2 3) (- 10 4))
; vm => 30
```

If you're working on paper, run
`sbcl --script run.lisp trace '(* (+ 2 3) (- 10 4))'`.
The offset on a line tells you what we're about to do.
The registers tell you what we've already done.

Move to offset `0027`, nine steps in. The result register
holds `(5)` and the stack holds the multiplication function.
Take two steps. We've looked up subtraction and lost the 5
from the result register. Find it on the stack.

Now leave your finger on that 5 and go to `0048`. Here's the
stack with the printed function objects abbreviated.

```text
top →  4    10    -    5    *
       └──────────┘    └────┘
       subtraction     still waiting
```

`CALL 2` takes two arguments and a function. It leaves
everything to the right of the line between the two groups
alone. Step once and you should see 6 in the result register.
The stack has exactly what it had before we started work on
the subtraction. One more `PUSH` and we have everything we
need to multiply.

In Chapter 2 the indentation in our trace was doing a lot
of work. Each time we indented, we were counting on SBCL
to keep the unfinished call for us. Here we can point to
the exact two entries that survived the subtraction.

## Lab · Five instructions suffice

Write your own loop for `GLOBAL`, `CONST`, `PUSH`, `CALL` and `RETURN`.
Use a bare session and restrict yourself to the primitive arithmetic
functions. Fetch, advance the counter by three, then execute. `PUSH`
copies the primary result to the stack. Here is one way to recover
the arguments, assuming `stack` holds your list and `count` is the
operand of `CALL`.

```lisp
(let ((args nil))
  (dotimes (i count) (push (pop stack) args))
  (let ((fn (pop stack)))
    (setf results (multiple-value-list (apply fn args)))))
```

Two reversals have put the arguments in source order. The function
is waiting underneath them. Try a nested call.

```lisp
(- (* 7 8) (+ 10 4))
; vm => 42
```

At the instant you call addition, the subtraction function and 56
must still be on the stack below the pending call. Compare your loop
with `vm-step` and `machine-instruction` in [machine.lisp](../src/machine.lisp).
Those functions also have to handle closures. We'll get there.

For the workbench, `(my-vm source)` takes a whole string and returns
the guest's values. Initially let `compile-one` generate the chunk
and run it with your own loop. Try `(practice :vm 14)`. Next we'll
replace the part that generated the instructions.

[Next · The branch whose address we don't know](15-branches.md)
