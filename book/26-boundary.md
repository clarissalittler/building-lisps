# 26. A quotation that outlives the reader

Back in Chapter 1 we decided that the reader could borrow
SBCL's conses. That decision has finally caught up with us.
Suppose I put `'(a b c)` in the body of a function. The reader
can build the list long before there's a guest heap to put
it in. By the time I call the function, `car` expects a word
that points into that heap.

We know how to copy three pairs. The interesting question is
what we should do on the *second* call.

Try the following at the **host** REPL, in the `building-lisps`
package. The two occurrences of `(letters)` call the same compiled
function. How many times does the guest reader see `(a b c)`?

```lisp
(defparameter *session*
  (new-heap-session :policy :copy :capacity 16 :library nil :stress t))
(heap-source "(defun letters () '(a b c))" *session*)
(heap-source "(eq (letters) (letters))" *session*)
```

Once, while reading the definition. The compiler kept a host
list in the constant pool of the function. The machine executes
`CONST` twice, with a collection in between. Our answer is `T`.

Suppose we wrote `CONST` by recursively copying the list into the
guest heap each time. The two lists would print exactly alike. We'd get `NIL`.

Here's the rule we'll implement. While a guest reference to a
literal survives, another load of that same pool object should
find the same guest object. This is a choice about one constant
in our machine. Don't generalize from this experiment to two
separately written quotations.

There's a small trap in the obvious fix. Suppose the first
time we execute `CONST` we replace the host list in the pool
with the address of its guest copy. What happens at the next
collection? If we ignore the pool, that address can go stale.
If we treat the whole pool as a root, we keep every literal
we've ever loaded from that chunk for as long as the chunk
lives.

Look again at the `eq` experiment. During the second call,
somebody is *still holding on to* the first answer. We have
to be able to find it. Once nobody is holding on to it we can
make a fresh copy next time and the old one won't be around
to object. We'd like a table that tells us where an object
went without itself giving the object a reason to stay.

## Keep a dictionary, then forget things

Index a table by host cons identity, using `eq`. Store a guest word
as the value. Try drawing the entries for the first call to `letters`.
There are three, one for each suffix. Now suppose the program saves
just the last two letters.

```lisp
(defun letters () '(a b c))
(let ((tail (cdr (letters))))
  (list (list 99) (eq tail (cdr (letters))) tail))
; heap => ((99) T (B C))
```

The pair containing `a` can go away. When we need it again, we
can make a new pair and point its cdr at the surviving tail. Two
easy mistakes here are to hold onto every literal ever loaded and
to leave an entry pointing at a position we've since handed out
to somebody else.

Read `refresh-literals` in [collectors.lisp](../src/collectors.lisp).
We wait until tracing has finished. With the marker we retain the
entries whose values were marked. With the copier we substitute the
forwarding word wherever one exists. In either case we delete the
other entries. This is the sense in which our table is *weak*.
It's an ordinary host hash table. We implement the rule ourselves.

## A reservation in the middle

Write `import-forest` in [words.lisp](../src/words.lisp) in stages.
Take a list of host objects as input. Allow two of them to have a
common tail.

1. Follow car and cdr links with an explicit worklist. Remember
   each cons you've seen. On a cache hit put its word on a list
   of temporary roots and stop descending that branch.
2. Count the missing conses. Reserve exactly that many positions,
   supplying the temporary roots. This can change the table.
3. Give each missing cons an empty guest pair and enter it in
   the table. Only then fill in the fields. Look up each cons
   afresh in the table and encode each integer. Return a list
   of words for the original inputs.

Why supply the temporary roots? Imagine the table still has the
tail we want, but the guest has just dropped its last reference.
We've already decided to allocate only one pair. If the reservation
itself sweeps away the other two, our arithmetic is suddenly wrong.

Allocating all the placeholders before filling them also lets us
handle cycles. Try making a circular list at the host prompt with
`(let ((x (list 1))) (setf (cdr x) x) x)`. Bind `*print-circle*`
to `t` before printing it. The reader from Chapter 1 has no
syntax for that graph.

## Going the other way

Now I'm sitting at the host prompt with an answer from the
guest. I'd like to keep it while I run another program on
the very same heap. Let's insist on two things. The answer
must still be there after the second program has run, and
two ways of reaching the same pair must still reach the
same pair.

```lisp
(let ((answer (heap-source "(let ((x (list 42))) (cons x x))" *session*)))
  (heap-source "(list 1 2 3 4)" *session*)
  (list (eq (car answer) (cdr answer)) (car answer)))
```

You should get `(T (42))`. The second computation can reuse the
whole guest heap. `export-words` built a host graph with a table
going the opposite direction. Look for the line where it creates
a host pair *before* it has either field. A closure gets a printable
description. To call a guest closure again, keep it in the guest
session, for example with `defparameter`.

We also make this round trip halfway through compilation.

```lisp
(defmacro first-of (form)
  (list 'car form))
(first-of (list (+ 40 2) 99))
; heap => 42
```

The compiler has a host tree for `(list (+ 40 2) 99)`. It imports
that tree as data, starts the compiled expander and exports its
answer. Now the compiler can emit code for the call to `car`.
The first time we run short of guest storage might be while we're
still trying to compile the program.

## Lab · Where did the copying stop?

```lisp
(let ((tail '(b c)))
  (let ((all (append (list 'a) tail)))
    (list all (eq (cdr all) tail))))
; heap => ((A B C) T)
```

Find `build-spine`. Make a version of `append` that copies the
final list as well. Which part of the answer changes? Restore the
original, then explain why the final argument is among the roots
passed to `reserve` even though we won't allocate a pair for it.

[Next · Will it fit?](27-pressure.md)
