# 61. Ask the generic function

At the beginning of Part X we gave the evaluator the ability
to choose a reader. I'd like to finish by giving a *guest
program* enough information to explain a choice.

Take the right product from the previous chapter. Before
installing the new method, ask for the methods that could
work on that product and its policy.

```lisp
; preload target/strategies.lisp
(let ((methods
        (compute-applicable-methods
          *simplifier* (list (right-child *tree*) *policy*))))
  (list (method-qualifiers (car methods))
        (eq (car methods)
            (find-method *simplifier* nil
              (list (find-class 'times-node) (find-class 'tidy))))))
; clos => (NIL T)
```

This tells us the first method has no qualifiers and it's
the one we expected. We'd need to know what to expect to
write that test. Could we get the method to tell us which
classes it specializes on?

## Cross the line into the MOP

A *metaobject* represents something about the implementation
of the language. We've already held classes, generic functions
and methods in ordinary variables. The metaobject protocol,
or MOP, describes operations on such objects. Some let us
inspect decisions. Others let a program participate in making
them.

We'll implement four inspection operations drawn from the
[MOP's generic functions](https://clos-mop.hexstreamsoft.com/generic-functions-and-methods/).
These names are extensions to our ANSI subset. Our versions
are ordinary built-in functions. We haven't made the protocol
itself open to method definition.

| Ask this | To find out |
| --- | --- |
| `class-direct-superclasses` | Which parents the definition named, including the implicit parent when omitted |
| `class-precedence-list` | How we resolved all the inherited ordering constraints |
| `generic-function-methods` | Which methods are installed, whether or not they'd match a particular call |
| `method-specializers` | What each required argument must match |

In [objects.lisp](../src/objects.lisp) return a fresh list
spine and share the objects on it. Why would a deep copy
that duplicated the class objects defeat the identity test
at the start of this chapter?

Here's how I'd use these questions to track down a method
that never seems to run. First ask the generic function
which methods it has. A miss at this point sends me back
to the file containing the definition. Then ask which
methods are applicable to the particular arguments I'm
looking at. A method that disappeared between those two
lists sends me looking at the specializers.

Finally, suppose the method is present in both lists but
comes second in the second one. Now I'd like to know what
the first method does with `call-next-method`. We can get
a fair way through this investigation before we need to
look at the body of a single method.

## A small inspector in guest Lisp

Let's make the last two questions a little easier to ask
at the prompt. Instead of a handful of printed method
objects I'd like to see one row per method, with the names
of the classes it expects in argument order. That will let
us read the dispatch decision alongside the original
`defmethod` forms.

```lisp
; preload target/strategies.lisp
(defun class-names (classes)
  (if classes
      (cons (class-name (car classes)) (class-names (cdr classes)))))

(defun describe-methods (methods)
  (if methods
      (cons (class-names (method-specializers (car methods)))
            (describe-methods (cdr methods)))))

(defun explain-call (fn x policy)
  (describe-methods (compute-applicable-methods fn (list x policy))))

(explain-call *simplifier* (right-child *tree*) *policy*)
; mop => ((TIMES-NODE TIDY) (BINARY-NODE STRATEGY) (T STRATEGY))
```

Start a fresh `sbcl --script run.lisp repl target/strategies.lisp`.
Paste [the inspector](../examples/inspect-methods.lisp), then
[the folding method](../examples/install-fold.lisp). Repeat
the final call to `explain-call`. The first row should now
read `(TIMES-NODE FOLDING)`. The old first row becomes the
destination of `call-next-method`.

Which rows actually execute? `binary-node` builds a list and
stops. The method specialized on `t` is applicable but never
runs for this node. Compare the list with the one for the
integer 2. Be careful to restrict this little inspector to
class specializers. An `eql` specializer is a different kind
of object.

## Return to the first reader

```lisp
(defclass instruction ()
  ((source-line :initarg :line :reader line-of)))
(define-condition bad-instruction (error)
  ((location :initarg :line :reader line-of)))
(let ((c (make-condition 'bad-instruction :line 19)))
  (list (class-name (car (method-specializers
                           (car (compute-applicable-methods
                                  #'line-of (list c))))))
        (handler-case (error c)
          (bad-instruction (problem) (line-of problem)))))
; mop => (BAD-INSTRUCTION 19)
```

The handler and the generic function now consult the same
class hierarchy. One chooses a dynamically established
handler. The other chooses a method installed in a function
object. Try taking the handler away. Does it make any
difference to the reader?

## Lab · A question about syntax

Return to the gauge from Chapter 55. Suppose we define a
macro `(current-reading)` that expands into an accessor
call. We'd like to write `(setf (current-reading) 42)`.
The original `setf` dispatcher would look for a writer
named `(setf current-reading)`. The version in the worked
sources now expands the place first. Who tells it
about the expansion? In which lexical environment should
that expansion take place?

We'll start with two macros that get a name wrong in different
ways. Then [Chapter 66](66-places.md) will give us enough machinery
to come back and expand the assignment to the reader.

[Next · Whose name is it?](62-capture.md)
