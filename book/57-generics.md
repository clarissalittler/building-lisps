# 57. A function with several bodies

Suppose we have two printers and two sorts of document.
The question “Can I print this?” has two arguments. Let's
give it two opportunities to make a decision.

```lisp
(defclass document () ())
(defclass photograph (document) ())
(defclass printer () ())
(defclass color-printer (printer) ())

(defgeneric print-mode (item device))
(defmethod print-mode ((x document) (p printer)) 'plain)
(defmethod print-mode ((x photograph) (p printer)) 'gray)
(defmethod print-mode ((x photograph) (p color-printer)) 'color)

(let ((photo (make-instance 'photograph))
      (ink (make-instance 'color-printer)))
  (list (print-mode (make-instance 'document) ink)
        (print-mode photo (make-instance 'printer))
        (print-mode photo ink)))
; clos => (PLAIN GRAY COLOR)
```

For the last call, how many of the methods could we use?
All three. The photograph is a document and the color
printer is a printer. Finding the applicable methods is
one job. Choosing what to do with them is another.

Where in the evaluator could we possibly make this choice?
When we read `print-mode` we haven't even read its arguments.
When we resolve the operator we know how many argument forms
there are, but `(make-instance 'printer)` is still a piece of
source. And when somebody writes `(funcall fn photo ink)`
the spelling `print-mode` might be nowhere in sight.

There is one place all these routes meet. At the instant
we're about to apply a function we have the callable object
and the actual arguments. We've used that moment before to
distinguish a primitive from a guest procedure. We can make
one more distinction there without changing the rules for
evaluating a single argument.

## Put an object in the function cell

Start in [state.lisp](../src/state.lisp). Give a
`guest-generic` its name, number of required arguments,
argument order and a list of methods. An empty list is fine.
Install the record in `session-functions`. The function lookup
rules of Chapter 6 still work.

In [invoke](../src/arguments.lisp) add a case for this new
kind of callable object. All the usual ways of reaching a
function will now reach our dispatch code.

```lisp
(defgeneric size-code (x))
(defmethod size-code ((x integer)) (+ 1 x))
(let ((fn #'size-code))
  (list (size-code 41) (funcall fn 41) (apply 'size-code '(41))
        (eq fn #'size-code)))
; clos => (42 42 42 T)
```

Now take away the `defgeneric`. The first `defmethod` can
establish the generic function. Try adding a method requiring
two arguments to `size-code`. We reject it at definition time.
For this implementation every method must agree on the number
of required parameters and whether there's a rest parameter.

## Peel the annotations off a method

Take the second method of `print-mode` apart on paper.

| Part | What we keep |
| --- | --- |
| Function name | `print-mode` |
| Required parameter names | `(x p)` |
| Specializers | The class objects for `photograph` and `printer` |
| Body | A guest procedure returning `gray` |

In [define-method](../src/methods.lisp) give an unannotated
parameter the specializer `t`. We can reuse the ordinary
procedure constructor once we've removed the annotations.
Keep the lexical scope. Try closing over a cell.

```lisp
(let ((calls 0))
  (defmethod ticket-count ((x integer))
    (setq calls (+ calls x))))
(list (ticket-count 2) (ticket-count 3))
; clos => (2 5)
```

For each candidate, pair up the required arguments with
their specializers. All positions must match. Extra arguments
in a rest list don't take part in dispatch.

## Lab · How many matches?

A dispatcher that stops looking after the first match might
print all our photographs correctly. How would we know it
had thrown away any information? Let's ask for the matching
methods themselves. An integer ought to qualify for the
general method as well as the one written expressly for it.

```lisp
(defmethod inspect-number (x) 'anything)
(defmethod inspect-number ((x integer)) 'whole)
(let ((ms (compute-applicable-methods #'inspect-number '(7))))
  (list (eq (car ms)
            (find-method #'inspect-number nil (list (find-class 'integer))))
        (null (cdr ms)) (null (cdr (cdr ms)))))
; clos => (T NIL T)
```

The empty list after `#'inspect-number` in `find-method` is
the list of qualifiers. We'll add some in Chapter 59.
[Compute-applicable-methods](https://www.lispworks.com/documentation/HyperSpec/Body/f_comput.htm)
returns the matches in precedence order. Try a symbol in
place of 7. Explain all three answers before running it.

Now replace the third method of `print-mode` in the source
with one for any document on a color printer.
For a photograph on that printer we have two different
claims to greater specificity. Which one wins?

[Next · Which argument wins?](58-order.md)
