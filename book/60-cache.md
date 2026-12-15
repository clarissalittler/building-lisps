# 60. Add a method while the program runs

Let's go back to a tree we know quite well. This time I'd
like to give the simplifier a new rule without rebuilding
the tree or asking anybody who saved the simplification
function to look it up again.

```sh
sbcl --script run.lisp repl target/strategies.lisp
```

In [strategies.lisp](../target/strategies.lisp) we turn each
internal node into a `plus-node` or a `times-node`. Leaves
remain ordinary integers or symbols. The generic function
`rewrite-with` takes a tree and a strategy. The method for a
binary node walks both children. More specific methods ask
it for the simplified children and drop identities.

```lisp
; dispatch lab
; preload target/strategies.lisp
(funcall *simplifier* *tree* *policy*)
; clos => (+ X (* 2 3))
```

The offline replay follows a single session. Each step
either edits the method list or makes one call on the whole
tree. The method list in the display is for the **right
product**. For the same recording on paper, run
`sbcl --script tools/dispatch-trace.lisp`. The [recorder](../tools/dispatch-trace.lisp)
uses the guest to ask which methods apply.

Compare the left product, `(* 1 x)`, with the right one,
`(* 2 3)`. One disappears and the other stays put. Would
you expect to be able to reuse the dispatch decision we
made on the left when we get to the right?

We can. Both calls give us a product and the same policy.
They'll use the same methods. What those methods discover
when they look at the children is an entirely different
matter. If we stored the *answer* to the first call and
reused it on the right, we'd have just proved that six
equals `x`. Keep an eye on exactly what we put in the
cache.

## Count the decisions

Select **First walk**. The seven calls to `rewrite-with`
encounter these combinations in order.

| Expression | Class | Decision |
| --- | --- | --- |
| Root | `plus-node` | Miss |
| Left product | `times-node` | Miss |
| 1 | `integer` | Miss |
| `x` | `symbol` | Miss |
| Right product | `times-node` | Hit |
| 2 | `integer` | Hit |
| 3 | `integer` | Hit |

The strategy is always a `folding` instance. Our guest groups
all the integers into a single class. Notice that 2 and 3
share a cache entry. What would happen if the entry contained
the answer we got for 1?

Implement `dispatch-methods` in [methods.lisp](../src/methods.lisp)
with a hash table belonging to the generic function. Key it
by the classes of the required arguments. Store the ordered
methods. Call them afresh with the actual arguments. We
bypass the cache altogether if *any* method of the generic
function has an `eql` specializer. Even a method that didn't
match 7 might match 0.

```lisp
; preload target/strategies.lisp
(funcall *simplifier* *tree* *policy*)
(funcall *simplifier* *tree* *policy*)
(dispatch-counts *simplifier*)
; mop => (10 4 4)
```

Those are cumulative hits, cumulative misses and current
entries. The second walk added seven hits.

## Change the rules

At your still-running REPL, paste this [new method](../examples/install-fold.lisp).
Then repeat the call on the original tree.

```lisp
; preload target/strategies.lisp
(defmethod rewrite-with ((x times-node) (p folding))
  (let ((form (call-next-method)))
    (if (and (consp form) (eq (car form) '*)
             (integerp (second form)) (integerp (third form)))
        (* (second form) (third form))
        form)))
(funcall *simplifier* *tree* *policy*)
; clos => (+ X 6)
```

The left product has already become `x` by the time
`call-next-method` returns. That's why we check `consp`.
On the right it returns `(* 2 3)`. We can do the multiplication.

At **Install** the entry count falls from four to zero.
`put-method` changes the existing generic function and
clears its cache. We deliberately discard the leaf entries
too. Which of the four entries could we safely have kept?

## Lab · Undo the change

Suppose a walk has just filled the cache with decisions
that use our new method. If we withdraw the method now,
there are two places to look for evidence of it. We can ask
which methods are installed, and we can ask the same old
function to walk the same old tree. Why bother doing both?

```lisp
(remove-method *simplifier*
  (find-method *simplifier* nil
    (list (find-class 'times-node) (find-class 'folding))))
(funcall *simplifier* *tree* *policy*)
```

Check the replay against your REPL. The earlier result
should be back. Next try replacing a method with another
with exactly the same specializers. The number of methods
doesn't change. Would a cache indexed by method count have
noticed?

The [tests](../tests/object-tests.lisp) make the addition,
replacement and removal experiments separately. We're ready
to ask the running program to explain its own decisions.

[Next · Ask the generic function](61-metaobjects.md)
