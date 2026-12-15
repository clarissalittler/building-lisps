# 18. A compiler that needs a running Lisp

In Chapter 9 we managed to add `or` to our Lisp without
editing the evaluator. I'd very much like to leave the compiler
alone too. Suppose we give it `(or nil 42)`. What would you
expect to find in the instructions it writes?

```sh
sbcl --script run.lisp dis '(or nil 42)'
```

Find the instruction that calls `or`. If you've spent any time
looking, I owe you an apology.

```lisp
; step
(or nil 42)
; vm => 42
```

You should see an anonymous temporary occupying slot zero, a load,
a conditional branch and a constant. The macro has already finished
its work before the first step. That observation leaves a slightly
awkward question. Who ran the macro?

There's a potential circle here. To compile a call to `or` we
have to run a macro. To run the macro on our new machine we'll
have to compile it. What lets us get started?

Open [the library](../lib/base.lisp) and look at the body of
the definition of `or`. It can build a list whose first element
is the symbol `or` without making a recursive call to the macro
while we're compiling the definition. By the time anybody
wants to expand that list, the expander is already available.
We used exactly this little interval between *making* a
function and *running* it when we implemented `labels`.

## Boot the library

Start `sbcl --load workbench.lisp` and switch to `building-lisps`.
Make two sessions, one without the library.

```lisp
(defparameter *small* (new-vm-session :library nil))
(defparameter *full* (new-vm-session))
(listing (compile-one "(or nil 42)" *small*))
(listing (compile-one "(or nil 42)" *full*))
```

In the first listing `GLOBAL OR` will try to find a function at
execution time. Don't be surprised when it fails. A global function
call can be compiled before the definition exists. A macro needs to
supply some source right now.

Load [the library](../lib/base.lisp) with `(vm-file "lib/base.lisp" *small*)`
and compile the expression again. Each top-level definition was read,
compiled and **executed** before the next form was compiled. The
`MACRO` instruction installed a compiled closure. The compiler can
now execute that closure on source objects and compile the result.

## The fork in compile-call

Copy `compile-call` from [compiler.lisp](../src/compiler.lisp) into
your scratch file under another name. Keep the ordinary call case from
Chapter 15. Before reaching it, look for a macro with this operator
name unless a local function hides it.

1. Start a fresh machine at the expander's chunk, with its captured
   frames and the current session.
2. Put the **unevaluated** operands in the argument register.
3. Run the machine and take its primary result.
4. Compile that result at the original call site in the caller's layout.

The compiler is a host program. The expander is guest bytecode. It
uses precisely the parameter and return machinery we just built.
There is no call to the tree interpreter in this path.

```lisp
(defmacro choose-one (test a b) `(if ,test ,a ,b))
(let ((answer 42))
  (choose-one t answer (car 17)))
; vm => 42
```

Replace the final form with `(macroexpand-1 '(choose-one t answer missing))`.
The explicit `macroexpand-1` call is different. The *running program*
has requested an expansion. Give the expander an `:expanded` return
record so it can return the replacement and a true flag to the caller.
No subsequent compilation of that replacement is implied.

```lisp
(defmacro keep (x) x)
(list (multiple-value-list (macroexpand-1 '(keep (+ 20 22))))
      (multiple-value-list (macroexpand-1 '(+ 20 22))))
; vm => (((+ 20 22) T) ((+ 20 22) NIL))
```

## Lab · An old piece of code in a changed world

Try this at the host prompt. Keep the chunk, not merely the source
string, between the two runs.

```lisp
(vm-source "(defmacro early () 5) (defun late () 6)" *full*)
(defparameter *old* (compile-one "(list (early) (late))" *full*))
(run-machine (start-machine *old* *full*))
(vm-source "(defmacro early () 7) (defun late () 8)" *full*)
(run-machine (start-machine *old* *full*))
(vm-source "(list (early) (late))" *full*)
```

You should get `(5 6)`, then `(5 8)`, then `(7 8)` for the three
lists. Look for `CONST 5` and `GLOBAL LATE` in `(listing *old*)`.
Which instruction would have to change to get 7 in the second list?

This is a real difference between the two implementations. The tree
interpreter expands a call when it reaches it. The compiler expands
the body while compiling the enclosing definition. It even compiles
both arms of an `if`. Keep macro definitions and special proclamations
in preceding top-level forms. Both engines support top-level `progn`
for a sequence of definitions. We haven't implemented the full Common
Lisp compilation environment.

## One last shadow

```lisp
(defmacro pick-value () 99)
(flet ((pick-value () 42)) (pick-value))
; vm => 42
```

Follow `compile-call` to `expand-for-compiler` and then `expand-once`
in [expansion.lisp](../src/expansion.lisp). In a scratch copy,
try making `local-operator` return `nil` for this call. That is where
the worked compiler consults `layout-funcs`.
If you get 99, a global macro has stolen a call from a lexical
function. The compiler needs the function namespace even when it
isn't emitting a function call.

[Next · An answer in transit](19-unwinding.md)
