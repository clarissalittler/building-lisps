# 22. Keeping one counter

If I give you both operations of a counter, I expect you to
be able to change the number and read it back. Suppose I
give you only the operation that adds one. You can still
use it tomorrow. What will the machine need to keep overnight?

Let's start with 40 and give ourselves six places to put
objects. I'll even waste one of them on a list containing 99
that nobody will ever ask for again. That's one object we
can agree to throw away. See if you can find any others.

```lisp
; heap lab
(progn
  (list 99)
  (let* ((n 40)
         (up (lambda () (setq n (+ n 1))))
         (see (lambda () n)))
    (list up see)))
```

Before stepping, try to predict the number of survivors if we keep
the returned list, keep only its car, or keep nothing. In the HTML
edition the two selectors let you repeat the experiment. If you're
using the Markdown, run `sbcl --script tools/heap-trace.lisp` to get
all six recordings as text.

The [recorder](../tools/heap-trace.lisp) compiles the [whole expression](../examples/heap-counter.lisp)
as **one** chunk. It starts without the library and gives the machine
six positions. After the computation it discards the finished
activation, selects a result and asks the collector to run. This
makes the root easy to see. The usual file runner separates top-level
`progn` forms and loads the library, so its addresses will differ.

We can get two quite convincing answers to the opening
question by inspecting the source. One integer ought to do
for remembering 40. Or perhaps we should count the two
functions that use it as well. Neither calculation tells us
whether we can safely reuse a particular spot in memory.

So we'll turn the question around. Suppose we've just handed
the result to a user. Starting with the thing we handed over,
what could we get to by looking inside it, then looking inside
what we found? Include every reference our representation
actually stores. We'll see in a minute why that last
qualification costs us something.

## Reconstruct the picture

The notation `@3` means “the object at index 3.” I've decoded the
integers and abbreviated the code objects.

```text
@0    frame     parent NIL    n 40    up @2    see @3
@1    pair      99            NIL
@2    closure   code for up   @0
@3    closure   code for see  @0
@4    pair      @3            NIL
@5    pair      @2            @4
```

The frame comes first. The compiler knows how many slots to give
the activation before it starts the first instruction. The pair at
`@1` belongs to a list whose value we immediately discard. Both
lambdas capture the same frame. We create the returned list from
right to left, so its second pair gets the earlier address.

Here's the part I want you to draw. Add an arrow from the result
register to `@5`. Add both edges out of each pair where the fields
contain addresses. Add the frame pointers stored in the closures
and the two closure pointers stored in the frame.

Take a pencil and follow every arrow you can get to, starting at the
register. If you've already visited an object, leave it alone the
second time.

## Throw away the list

With the whole list we reach five objects. With only `up` we start
at `@2`. That takes us to `@0`, which takes us straight back to `@2`
and also to `@3`. Three objects survive. The code for `up` never
mentions `see`, and yet we have kept `see` alive.

This is a consequence of our choice in Chapter 16. We capture an
entire frame. A collector that correctly respects that representation
can retain things we will never use again.

Now drop the last root. There are still several arrows in the
picture. How many have a path from the running program? None.
The frame and the closures keep pointing at each other until we
reclaim them. Counting incoming arrows and freeing only objects with
a count of zero would leave that cycle sitting there.

## From slot numbers to mutable storage

In Part IV, the address `(1 . 0)` meant “go out one frame and look
at slot zero.” The instruction still says exactly that. Now a frame's
field zero contains its tag, field one points to its lexical parent
and fields two onward contain the slots. Follow the parent link once,
then read field 2.

```lisp
(let* ((n 40)
       (up (lambda () (setq n (+ n 1))))
       (see (lambda () n)))
  (list (funcall up) (funcall up) (funcall see)))
; heap => (41 42 42)
```

Find `heap-slot` in [heap-vm.lisp](../src/heap-vm.lisp). Implement
`LOAD` and `STORE` using that walk. Now make a second call to the
function that constructs the counter.

```lisp
(defun make-pair-of-functions (n)
  (list (lambda () (setq n (+ n 1))) (lambda () n)))
(let ((a (make-pair-of-functions 10))
      (b (make-pair-of-functions 20)))
  (list (funcall (car a)) (funcall (second a)) (funcall (second b))))
; heap => (11 11 20)
```

There are two different storage locations for `n`. Within each
pair they must remain shared, even if the objects acquire entirely
different addresses halfway through the experiment.

## Lab · Save a slot or save an object?

Rewrite the first program to put both lambda expressions directly
in the final call to `list`. Leave the binding for `n`. Predict the
number of survivors when only the first closure is kept.

We still allocate two closures, but the frame no longer needs slots
for them. The first closure reaches only the frame. The second one
can go. That saved object came from changing the program we compiled.
In a later compiler we might try to achieve the same effect without
asking the programmer to rewrite anything.

When we [save an image](71-images.md) we'll put the two closures
inside a cycle. Which parts of today's picture have to survive if we
want the next process to see the next increment?

[Next · Where do we start looking?](23-roots.md)
