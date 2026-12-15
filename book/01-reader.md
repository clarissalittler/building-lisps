# 1. The pair hiding in the punctuation

Suppose the two of us are going to write a little desk calculator.
You'll do the arithmetic. I'll take care of getting what somebody
typed into a shape you can work with.

Our first customer types `(+ 1 2)`. What would you like me to
hand you?

I could give you the string `"(+ 1 2)"`. You'd have to step past
the opening parenthesis, pick out the `+`, skip a space and decide
where the first number ends. You might reasonably wonder what my
contribution to this project was going to be.

Suppose instead I give you a list. You can ask for its first
element and get the symbol `+`. Ask for its second element and
you get the integer 1, ready to do arithmetic with. Whether the
customer typed `1` or `01`, or leaned on the space bar for a while,
is now entirely my problem.

The part of a Lisp that does my job is called the *reader*. The
part that does yours is the *evaluator*. We'll write the reader in
this chapter. In the next one we'll sit down to write the
evaluator and see whether we gave it everything it needs.

## What changes when we read?

Let's try the arrangement before we implement it. You'll need a
[copy of the code](https://github.com/clarissalittler/building-lisps)
and Steel Bank Common Lisp (SBCL). Open a terminal in the directory
that contains `workbench.lisp` and run this shell command.

```sh
sbcl --load workbench.lisp
```

SBCL is our *host*, the Common Lisp we're using to build another
Lisp, our *guest*. The [workbench](../workbench.lisp) loads a
working version of the guest so we can try out the pieces as we
replace them. At SBCL's `*` prompt, enter the following line to
make the book's definitions available by their short names.

```lisp
(in-package :building-lisps)
```

You're now in a read-eval-print loop, or REPL. SBCL reads what you
type, evaluates it, prints the answer and waits for another expression.
Try these two expressions one at a time. The double quotes matter.

```lisp
(+ 1 2)
(read-one "(+ 1 2)")
```

The first gives 3. In the second, SBCL hands a string to `read-one`,
the reader we'll be writing. Out comes `(+ 1 2)`. It looks suspiciously
as though we've just printed what we were given.

Here's a way to tell. `length` counts the characters in a string
and the elements in a list. `elt` picks one out, counting from zero.
Ask both questions of the string and then of the reader's answer.

```lisp
(let ((source "(+ 1 2)"))
  (list (length source) (elt source 1)))

(let ((form (read-one "(+ 1 2)")))
  (list (length form) (elt form 1)))
```

You should get `(7 #\+)` and `(3 1)`. The second character of the
string is a plus sign, which Common Lisp prints as `#\+`. The second
element of the list is a number. Try putting three spaces just after
the opening parenthesis *inside the string* in both experiments.
Which answer changes?

We'll call an object we intend to evaluate a *form*. We can do
quite a lot with a form before we evaluate it. For instance,
`(rest (read-one "(+ 1 2)"))` gives us `(1 2)`, the two numbers
you wanted for your half of the calculator.

## What does the reader have to build?

We'd like to be able to get at the first element and the rest
separately. Common Lisp has a particularly convenient object for
storing two things, a pair called a *cons*. Try making one at
the same prompt.

```lisp
(let ((pair (cons 1 2)))
  (list (car pair) (cdr pair)))
```

`car` retrieves the first thing we put in the pair and `cdr`
retrieves the second. The result is `(1 2)`. Now suppose we use
the second half of each pair to hold the *rest of a list*. What's
the rest of the list after the 2? The empty list, which Common Lisp
also calls `nil`. That gives us a place to start building.

```lisp
(cons 2 nil)
(cons 1 (cons 2 nil))
(cons '+ (cons 1 (cons 2 nil)))
```

You should see `(2)`, then `(1 2)`, then `(+ 1 2)`. The little
quote in `'+` tells SBCL we want the symbol itself. Draw each
cons as two boxes, with an arrow wherever a box refers to another
cons. We built the rightmost pair first.

```text
           car cdr
            ↓   ↓
(+ 1 2)   [ + | • ]──▶[ 1 | • ]──▶[ 2 | NIL ]
                      └─────── (1 2) ───────┘
```

Follow the first arrow. There's the list you got from `rest`.
On a nonempty list, `first` and `rest` give us the `car` and `cdr`
of the first cons. So we already know how to build the object we
want to hand to the evaluator. The remaining difficulty is that
the customer insists on typing the left end first.

## Build a reader in three passes

We'll begin with the bits that go in the left halves of those
boxes, numbers and symbols. Then we'll let parentheses tell us
which objects belong in a list. Finally we'll give the person
typing a way to specify exactly what goes in the last `cdr`.

Keep the REPL running. The workbench has created `work/my.lisp`
for you if it didn't already exist. Open that file in your editor.
Put your definitions after the package declaration, save the file
and type `(reload)` at the REPL after each edit. Redefinition
warnings are fine. You can start a fresh SBCL with `sbcl --load load.lisp`
to get the original definitions back.

Call your reader `my-read` so you can compare it with `read-one`.
We'll borrow the host's integers, symbols and conses. Leave the
host's `read` and `read-from-string` alone. They already know the
solution to this problem and several hundred other problems we
haven't asked them to solve.

### Pass 1 · A cursor and an atom

Set the parentheses aside for a moment. Can we read just the
`+`? How about `01`? Each of these is a *token*, a stretch of
characters we'll take as a unit. In our little language both
tokens stand for *atoms*, objects that aren't conses. We have
two jobs even here. We have to find the end of the token and
decide which object it stands for.

Suppose we've just read the 12 in `(12 345)`. The routine that
found the end of `12` knows where it stopped. The routine
assembling the list needs to know where to look for the 345.
We could return the unread part of the string along with the
integer. Instead we'll keep the original string and share an
index into it. The index will always point at the next character
we haven't used. This is our *cursor*.

For this first pass we'll borrow three helpers from
[reader.lisp](../src/reader.lisp). They're already loaded.
`whitespace-p` recognizes spaces and other blank characters,
`delimiter-p` tells us when to stop collecting characters and
`atom-from-token` turns the collected characters into an object.

Copy the following into `work/my.lisp`. Here `labels` introduces
local functions that all share the same cursor, `i`. The one to
keep an eye on is `datum`. Its job is to read one object and leave
`i` just past it. For the moment the only thing it can read is
an atom.

```lisp
(defun my-read (source)
  (let ((i 0))
    (labels ((peek ()
               (when (< i (length source)) (char source i)))
             (take ()
               (prog1 (peek) (incf i)))
             (skip ()
               (loop while (whitespace-p (peek)) do (take)))
             (token ()
               (let ((start i))
                 (loop until (delimiter-p (peek)) do (take))
                 (subseq source start i)))
             (datum ()
               (skip)
               (when (delimiter-p (peek)) (error "Expected atom at ~D" i))
               (atom-from-token (token))))
      (let ((answer (datum)))
        (skip)
        (when (peek) (error "Extra input at ~D" i))
        answer))))
```

Walk through `" -17 "` with a finger on the character at position
zero. `peek` tells us there's a space under our finger. We could
ask a dozen times and get the same answer. `take` moves our finger
one place to the right and gives us the character we just passed.
That little `prog1` is important. It saves the result of `peek`,
increments `i` and returns the saved character.

After `skip`, `i` is 1. The token starts there and ends when we
see the space at position 4. `subseq` takes just the characters
at positions 1, 2 and 3. We let `skip` deal with the space. This
division of labor will matter when the character that stopped
the token is a right parenthesis somebody else is waiting for.

Save, type `(reload)` and try `(my-read " -17 ")`, `(my-read "01")`
and `(my-read "+")`. You should get `-17`, `1` and the symbol `+`.
Try `(my-read "a b")` too. The call to `datum` succeeds, but
`my-read` promised to read a string containing just one object.
It finds the `b` at offset 2 and complains. If SBCL enters the
debugger, select the restart that returns to the top level,
usually `abort`.

How did we know that `-17` was a number and `-` was a name?
So far we've been letting `atom-from-token` make that decision.
Write your own `my-atom-from-token` in the same file, above
`my-read`, and change the call in `datum` to use it. That leaves
the original helper intact for comparisons with `read-one`.

Skip an initial sign for the digit test.
Insist on **at least one** remaining digit before using `parse-integer`.
Why? `(every #'digit-char-p "")` returns true. Without the length check,
you've made subtraction a rather difficult operation to spell.

For a name, uppercase the token and call
`(intern name :building-lisps.names)`. That package inherits the host's
standard CL symbols. A fresh name like `WOMBAT` lives in the guest names
package. `QUOTE` resolves to the very symbol used in our evaluator's
`case` clauses. Interning gives repeated names a stable identity.

```lisp
(eq (my-read "wombat") (my-read "WOMBAT"))
```

That host experiment should give `T`. No value has been assigned to
`WOMBAT`. In fact, we haven't implemented assignment.

Our grammar is deliberately small. Names start with a letter or one of
`+-*/<>=!?_` and may also contain digits thereafter. Signed decimal
integers take precedence. Leave out floats, strings, escapes and package
prefixes. Fail on unsupported punctuation so a typo has a fighting chance
of being noticed.

### Pass 2 · Parentheses

Now try `(my-read "(+ 1 2)")`. We know how to read every one
of the elements. We fail at character zero.

Consider `(a (b c) d)`. The first opening parenthesis starts a
list. The second one starts another list while the first one is
still waiting for its second element. If I can persuade `datum`
to hand me back *one object* and leave the cursor just past it,
the outer list builder need never find out how many characters
went into making that object. It can ask for the next one, `d`.

There are two questions here. `datum` asks “What kind of object
starts here?” and `items` asks “Is there another object in this
list?” The same character, `)`, is an error in answer to the
first question and a perfectly good answer to the second.

Replace the last two lines of `datum` after `(skip)` with a
`case` on `(peek)`. On an opening parenthesis consume it and
call a new local function `items`. Signal an error on end of
input or a stray closing parenthesis. Otherwise read an atom
as before.

Try writing `items` alongside `datum` before reading on. It owns
the matching close parenthesis. It may call `datum` on each
element, even when the element is a list. This is why we used
`labels`, whose local functions may call one another.

One serviceable first version is recursive.

```lisp
(items ()
  (skip)
  (cond ((null (peek)) (error "Unclosed list"))
        ((eql (peek) #\)) (take) nil)
        (t (cons (datum) (items)))))
```

In `#\)` the close parenthesis is a character. The next close parenthesis
ends the call to `eql`. This is a good moment to turn on syntax highlighting.

Trace `(+ 1 2)`. Each call to `items` reads one element and
waits for the rest. When we reach the close, we finally know
what to put after the 2. As the calls return we build `(2)`,
then `(1 2)`, then `(+ 1 2)`, in exactly the order we did by hand.

Reload and try `(my-read "(+ 01   2)")`. Here's how we'll write
that experiment in the rest of the book.

```lisp
(+ 01   2)
; read => (+ 1 2)
```

The first line is guest input. The comment says which part of
the implementation to run and what answer to expect. For a `read`
example, give `my-read` the input as a string, including any
parentheses. If you type the first line directly at the host
prompt, SBCL will happily give you 3.

Here's a particularly good test of who consumes each parenthesis.

```lisp
(1 () (2 -3) ())
; read => (1 NIL (2 -3) NIL)
```

Trace just `(1 () 2)` if you lose your place. At the inner close,
`items` returns `nil`. The outer call still owes us a cons whose
car is that very `nil`. Using `nil` for “no more objects” in the
element loop would lose the empty list. Using it for “no more
characters” in `peek` is fine. A character can't be `nil`.

### Pass 3 · A cdr of your choosing

Earlier we made a pair with `(cons 1 2)` and immediately took
it apart. This time, let SBCL print the pair itself. You'll see
`(1 . 2)`. Can our reader build that pair yet?

Try `(1 2)` on paper. By the time `items` returns, we've built
`(cons 1 (cons 2 nil))`. That's two pairs. We'd like a way to
say “put the 2 directly in the cdr of the first pair.” That's
what the dot does.

Here are three inputs for the reference reader. Predict how many
conses each will need before trying them at the host prompt.
If SBCL prints `BUILDING-LISPS.NAMES::A`, that's the `A` we
interned in the guest names package. I'll leave the package name
out of the drawings.

```lisp
(read-one "(a b c)")
(read-one "(a . (b . (c . ())))")
(read-one "(a b . c)")
```

```text
(a b c)       [ A | • ]──▶[ B | • ]──▶[ C | NIL ]

(a b . c)     [ A | • ]──▶[ B | C ]
```

Try to draw a third picture for the middle input. You'll run out
of reasons to do so fairly quickly. Work from the inside out.
`(c . ())` puts the empty list in the last cdr, just where we'd
have put it anyway. The printer can follow the chain of pairs,
but it can't tell you which spelling you used. You can check
this with `(equal (read-one "(a b c)") (read-one "(a . (b . (c . ())))"))`.

The recursive `items` already has a place where it supplies
`nil`. We could arrange for it to read a different tail there.
But look at how much work we've left pending by the time we
get to the dot in `(a b . c)`. Having read `a`, we have to wait
for the rest of the list before we can call `cons`. Having read
`b`, we have to wait again.
Even a long, completely flat list leaves us with a long succession
of unfinished calls. We can store the elements we've already seen
in an ordinary list instead. The cheap end of a list to add to is
the front, which explains the slightly peculiar order we're about
to get them in.

Try switching to a loop. Push each object onto a temporary list
named `backwards`. When you find a close, consume it and return
`(nreverse backwards)`. Try your ordinary lists again.

Now watch for a lone dot where you'd otherwise start an element.
Demand at least one preceding element, consume the dot, read one
object for the tail, skip whitespace and insist that the very next
character is the closing parenthesis. Remember to consume it too.

Pause with `(a b . c)` just after you've read `c`. You have `(B A)`
and `C`. Which of the following builds the right result?

```lisp
(reverse (cons 'c '(b a)))
(nreconc (list 'b 'a) 'c)
```

The first makes `(A B C)`. The second reverses the fresh spine and
attaches `C` directly as its last cdr. Use `nreconc` only on cells you
own. In particular, don't destructively reverse a quoted constant.

```lisp
(a b . c)
; read => (A B . C)
```

```lisp
(a . (b . (c . ())))
; read => (A B C)
```

### What becomes of a quote?

When we built the list by hand we used `'+` to get a symbol.
What should our reader hand the evaluator if the customer
types `'(+ 1 2)`? The evaluator will need to know that somebody
put a quote there. We can save it the trouble of learning about
punctuation by handing it the list `(quote (+ 1 2))`. We already
know how to build everything in that list.

Add two prefix cases in `datum`. A single quote consumes itself
and returns `(list 'quote (datum))`. Notice the two jobs here.
The quote on `quote` is for the host. The symbol it puts at the
front of the list is for the guest.
For `#'` use `function` in place of `quote`. Reject other `#` syntax.

A comment, on the other hand, is of no interest to the evaluator.
Teach `skip` to consume a semicolon through the end of its line,
then resume skipping. Try these last two examples.

```lisp
'(+ 1 ; still data
    2)
; read => (QUOTE (+ 1 2))
```

```lisp
#'car
; read => (FUNCTION CAR)
```

The host printer may abbreviate the lists again. Inspect
`(car (my-read "'x"))` to see the actual first element. Compare the
[standard single-quote rule](https://www.lispworks.com/documentation/HyperSpec/Body/02_dc.htm)
and [sharpsign dispatch table](https://www.lispworks.com/documentation/HyperSpec/Body/02_dh.htm)
with the two cases you just wrote.

## Try to break it

Try `()`, `(a . nil)`, `(. a)`, `(a . b c)`, an isolated quote and
`(a ; )`. Only the first two should succeed. In the last case the
comment ate the close. If it hangs, find a branch of your loop which
can repeat without consuming a character or returning.

Run `(practice :read)` to check your reader against the marked
examples. Compare your result with [the complete reader](../src/reader.lisp).

It's time to hand over our half of the calculator. Repeat the
experiment we started with, using your own reader this time.

```lisp
(let ((form (my-read "(+ 1 2)")))
  (list (first form) (rest form)))
```

You should get `(+ (1 2))`. There's the symbol that tells you
which operation to perform, and there are the two numbers.
Try `"(f 41)"` in place of `"(+ 1 2)"`. We can pick out `f`
and its argument just as easily, without settling the question
of where to look for the scoring rule.

For now, put `(+ 1 2)` back. We still owe ourselves an explanation
of 3.

[Next · The argument we didn't evaluate](02-calculator.md)
