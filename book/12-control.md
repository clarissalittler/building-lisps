# 12. Getting out

We're halfway through simplifying a tree and we're about to
spend a unit we haven't got. Our caller is waiting for a
simpler tree. Its caller is waiting for the other child of
an addition. We'd like to tell the person who set the budget
that we're out of money, preferably before anyone tries to
add `exhausted` to anything.

We could test the second return value after every recursive
call and pass the bad news along. Or the person setting the
budget could give us a destination to jump to. That sounds
straightforward until two people set budgets.

Two pieces of code can have the same nesting and very different ideas
about where they're going. Predict the result of each before reading on.

```lisp
(block out
  (let ((leave (lambda () (return-from out 17))))
    (block out (funcall leave))
    42))
; cl => 17
```

```lisp
(catch 'out
  (let ((leave (lambda () (throw 'out 17))))
    (catch 'out (funcall leave))
    42))
; cl => 42
```

The first `leave` refers to a block visible where the lambda was
written. The second `leave` looks for the nearest matching catch
active when the lambda runs. The inner catch receives 17, at which
point the outer body has one more expression to evaluate.

Try explaining the two answers using only the name `out`.
Both pieces of code have two of those, and in both programs
the inner one is the most recent one we entered. The missing
piece is *when we chose which one we meant*.

This is the same argument we had about the two values of `x`
in Chapter 3 and the two budgets in Chapter 10. This time
the thing associated with a name is a place to continue the
computation. In the first program that place is past the 42.
In the second it's just before the 42. On a printout of the
program you can mark those places with a pencil. How do we
make something we can put in a table?

## Make a destination

The host already knows how to transfer control up its stack. Let it
do the jumping. We have to decide **where** to jump, decide which
guest values to take along and keep a guest program from accidentally
jumping to a host catch.

For `block` make a fresh symbol, install it under the block name in
a child lexical scope and enter a host `catch` with the symbol as its
tag. The fresh symbol represents one activation.

```lisp
(defun eval-block (name body scope)
  (let ((key (gensym)) (child (copy-scope scope)))
    (push (cons name key) (scope-blocks child))
    (catch key (eval-body body child))))
```

For `return-from` look up the literal name in `scope-blocks`. Use
the resulting key in a host `throw`. Evaluate the optional result
form and transfer all its values. If omitted, supply a single `nil`.

A closure can remember the destination after it has ceased to be
legal to go there. Try this in the guest REPL.

```lisp
(let ((old (block done (lambda () (return-from done 1)))))
  (block done (funcall old)))
```

Expect a control error. The new block has the right spelling and the
wrong identity. In our interpreter the host discovers the missing
activation when it tries to throw to the old key. See the standard on
[block](https://www.lispworks.com/documentation/HyperSpec/Body/s_block.htm)
and [return-from](https://www.lispworks.com/documentation/HyperSpec/Body/s_ret_fr.htm).

When I search a list I usually know I'm done well before the
bottom of the function. I could put a `block` around the body
and name it after the function. If you and I keep writing
exactly that same wrapper, perhaps the evaluator could supply
it for us.

Give each named function an implicit block around its body. The
function name is a perfectly good block name. This rule belongs in
[call-procedure](../src/arguments.lisp) after the parameters have
been bound. Each recursive call gets its own key.

```lisp
(defun search-list (needle xs)
  (if (null xs) (return-from search-list nil))
  (if (eql needle (car xs)) (return-from search-list xs))
  (search-list needle (cdr xs)))
(search-list 'b '(a b c))
; cl => (B C)
```

## Move the lookup to the other stack

For `catch`, evaluate the tag expression, allocate a fresh host key
and extend a **dynamic** association list called `*catches*` for the
duration of the body. Give `throw` the following jobs in order.

1. Evaluate the tag form and keep its primary value.
2. Evaluate the result form and save all the results.
3. Find the nearest active tag that is `eq` to the first value.
4. Throw to its private key, using `values-list` to deliver the results.

The library helper `lookup` uses the default `assoc` comparison,
`eql`. For catch tags we must request `eq` explicitly. Check this
in [the dispatcher](../src/interpreter.lisp). Using symbols for every
test would make it awfully hard to discover that mistake.

```lisp
(let ((tag (list 'exit)))
  (multiple-value-list
    (catch tag (throw tag (values 20 22)))))
; cl => (20 22)
```

Two separately allocated lists which happen to print as `(EXIT)`
wouldn't do. Check the [catch](https://www.lispworks.com/documentation/HyperSpec/Body/s_catch.htm)
and [throw](https://www.lispworks.com/documentation/HyperSpec/Body/s_throw.htm)
entries for the evaluation order and tag test.

## Lab · Leave a forwarding address

A cleanup has to run on normal return, on an escape and on an error.
Adding a second expression to a `progn` handles precisely one of those
situations and even then gives you the wrong result.

```lisp
(multiple-value-list
  (unwind-protect (values 1 2) (values 3 4)))
; cl => (1 2)
```

Use the host [unwind-protect](https://www.lispworks.com/documentation/HyperSpec/Body/s_unwind.htm)
around the recursive evaluation of the protected form. Evaluate the
cleanup sequence in the current lexical scope. Here is the test I
would keep even if I had to throw out the rest of the chapter.

```lisp
(defparameter *depth* 0)
(let ((log nil))
  (list
   (multiple-value-list
    (catch 'done
      (unwind-protect
          (let ((*depth* 1))
            (unwind-protect (throw 'done (values 4 5))
              (setq log (cons *depth* log))))
        (setq log (cons *depth* log)))))
   log *depth*))
; cl => ((4 5) (0 1) 0)
```

Draw the stack from the catch inward. There is an outer cleanup,
a dynamic binding, then an inner cleanup. Take them off in reverse
order. The inner cleanup still sees 1. Restore the binding. The
outer cleanup sees 0 and pushes it in front of 1. The catch receives
both results.

Now try changing the cleanup itself into an escape.

```lisp
(catch 'done (unwind-protect (throw 'done 1) (throw 'done 2)))
; cl => 2
```

The second transfer supersedes the first. Write this case down for
the bytecode machine. A single global variable named “the answer we
were about to return” is beginning to look a little optimistic.

[Next · The simplifier](13-simplifier.md)
