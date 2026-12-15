# 63. Carry an environment with the form

Move `credit` inside a `let`. Now there is no global function
we can ask for. We still want the helper that was visible
where we wrote the macro. Let's see whether we can keep it.

We're back in the Lisp-1 of Chapter 3. We'll expand one form
into the language we already know how to interpret. The
evaluator at the far end of this experiment won't change.

Imagine that I cut `tmp` out of the call with scissors and
pasted it into the expansion. I'd like one more thing on
that scrap of paper. I'd like the address of the place I
cut it from. Then, if there's any doubt about what the
author meant by `tmp`, I can go back and look.

Read the example from the outside in. The first `let` supplies
the helper we want. The `let-syntax` gives the macro a local
name, `add-credit`. Skip its definition for a moment and find
the call at the bottom. Mark the `tmp` that belongs to the
caller. Now look for the one place in the definition where
we put the caller's piece of paper back into the program.

```lisp
(let ((credit (lambda (x) (+ x 1))))
  (let-syntax
      ((add-credit
         (sc-macro-transformer
           (lambda (form use definition)
             (list 'let '((tmp 39))
                   (list 'credit
                         (list '+ 'tmp
                               (make-syntactic-closure use nil (second form)))))))))
    (let ((credit (lambda (x) (+ x 100))) (tmp 2))
      (add-credit tmp))))
; syntax => 42
```

```sh
sbcl --script run.lisp expand < examples/sealed.lisp
sbcl --script run.lisp syntax < examples/sealed.lisp
```

The first command stops after expansion. The second passes
the resulting form to `lisp-1`. Look for the final call in
the first command's output.

```text
(#:CREDIT-1 (+ #:TMP-6 #:TMP-4))
```

Follow those three names back to their binders. The two
numbers come from different `let` forms. The function comes
from the outermost one.

Why keep an entire environment for one name? Try giving
`add-credit` the argument `(+ tmp (credit 0))`. Now we
have a piece of source with three names in it. Its `credit`
should find the caller's helper, while the `credit` in
the surrounding expansion should find the other one. No
single decision about what to do with the spelling
`credit` will get both of them right.

## What gets closed over?

A procedure closure saved a body and the environment in
which to interpret it. A *syntactic closure* saves a piece
of source and an environment in which to resolve its names.
We also give it a list of exceptions, names to leave open
for the surrounding context.

Our experiment borrows the idea from
[MIT/GNU Scheme's syntactic closures](https://www.gnu.org/software/mit-scheme/documentation/stable/mit-scheme-ref.pdf#page=56).
We've chosen a three-argument transformer interface for our
guest. `form` is the whole call. `use` describes the place
where we encountered it. `definition` describes the place
where the transformer was defined.

By default the transformer builds syntax in the definition
environment. In our example, `(second form)` is the symbol
`tmp` supplied by the caller. We wrap just that piece in a
closure over `use`, with an empty list of exceptions. Try
removing the wrapper. Which `tmp` will the transformer have
put into the addition twice?

## Build the expander in two passes on paper

In [syntax.lisp](../src/syntax.lisp), start with `fresh-name`
and `expand-syntax`. Give every lexical binder its own
uninterned symbol. Keep an association list from the original
identifiers to those new symbols. A `let` initializer uses
the old environment. The body gets the extended one.

Now add `let-syntax`. Its entries describe transformers.
When an entry appears in operator position, hand the whole
call and the current environment to the transformer. Expand
the answer in turn. For `sc-macro-transformer` evaluate the
lambda with our guest `lisp-1`. We provide it with list
operations and `make-syntactic-closure`.

We need one more distinction. Two pieces of syntax can
spell `tmp`, yet only one should bind to a newly introduced
`let`. For every introduction create a table of marked
identifiers. The mark carries a spelling and a fallback
meaning. Look for an exact binding of the marked identifier
first. Failing that, use its saved meaning.

Within one introduction repeated uses of the same name must
get the same mark. Across introductions they must get
different marks. What happens to the binder in our example
if we allocate a new mark for *every occurrence* instead?

## Lab · Leave exactly one name open

Let's try to keep the useful part of `with-it`. I'd like
the macro to supply `it`, but I reserve the right to add
an offset of my own. To make mistakes visible we'll give
both names a value on each side of the expansion.

```lisp
(let ((it 7) (offset 2))
  (let-syntax
      ((given
         (sc-macro-transformer
           (lambda (form use definition)
             (list 'let '((it 40) (offset 100))
                   (make-syntactic-closure use '(it) (second form)))))))
    (given (+ it offset))))
; syntax => 42
```

The exception `it` takes its meaning from the new `let`.
The caller keeps control of `offset`. Try `nil`, `(offset)`
and `(it offset)` as the exception list, quoting the two
nonempty lists. I get 9, 107 and 140.

This control costs us some attention. Forgetting one wrapper
around an input expression can change the result. Suppose
we could identify all the input expressions just by looking
at the shape of a macro call. Could we do the wrapping
automatically?

[Next · Patterns that remember bindings](64-rules.md)
