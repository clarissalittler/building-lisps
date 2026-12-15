# 68. Whose X is it?

We spent the last few chapters making sure an occurrence
of a name found the right binding. Here's a question we
were letting the host answer for us. When we looked up
`x` in an association list, how did we recognize another
occurrence of `x` in the first place?

Suppose two authors each use the symbol `x` to label a
column in a table. Neither has any intention of evaluating
it. If I load both tables into the same Lisp, can I still
tell which column belongs to which author?

We'll give each author a package, `red` or `blue`. Both
publish the name `x`. Read `red:x` as a request for the
symbol that Red publishes under that name. The interesting
case is the plain `x`, with no directions attached.

```lisp
(defpackage :red (:use :cl) (:export :x))
(defpackage :blue (:use :cl) (:export :x))
(in-package :red)
(list (eq 'x 'red:x) (eq 'x 'blue:x)
      (eq 'red::secret 'secret))
; live => (T NIL T)
```

Try that in `sbcl --script run.lisp repl`. Quoting both operands
rules out a clever trick with environments. Even `quote` gets its
argument after the reader has done its work.

Our lookup uses the identity of symbols. By the time it
runs there's no string comparison left to do. In a small
program the arrangement we made in Chapter 1 seems ideal.
Then you load two files whose authors independently thought
`helper` would be a nice private name. The second author
has just replaced a function the first author is still
using. We'd like to give each of them a place to intern
the name without disturbing the other.

## Put a table in front of the environment

Go back to [Chapter 1](01-reader.md). When we interned a spelling we
got two services for the price of one. We could read `foo` twice and
get the same object, and we had already decided *which* table to use.
Keep the first service. Give the second decision to the session.

In [live.lisp](../src/live.lisp), start with a `namespace` containing
a name, a list of exports and a hash table. Use `equal` for the keys.
Reading the next occurrence of a token can allocate a perfectly new
string. Within a table, the **value** under that key must be the
same symbol every time. Make it with `make-symbol` on the first miss.

Work through the third quote above. Split at the first colon, select
RED, recognize a second colon and look up SECRET. Try it with a
single colon. The reader checks the export list before interning.
That check also applies inside a branch of an `if` we won't take.
Where would you put it if we wanted privacy enforced at run time?

There's a small complication. We would like `let` to keep working
after `in-package`. Look at `resolve-token`. We reuse the original
token grammar and inherit the names exposed by the host CL package.
This also takes care of `nil`. Our guest library doesn't grow every
procedure in CL merely because the reader recognizes the names.

```lisp
(defpackage :red (:use :cl) (:export :x))
(defpackage :blue (:use :cl) (:export :x))
(let ((red:x 40) (blue:x 2)) (+ red:x blue:x))
; live => 42
```

Neither `let` nor `lookup` needed an extra argument. By the time
they run, the reader has made the distinction permanent.

## Lab · Count the symbols

Create RED again with the identical declaration. Does the first
test still pass? Now try the same spelling in two fresh sessions.
Check with host `eq` on the two quoted answers. The default reader
shares its old names across sessions. Our explicitly created
packages get fresh tables. The host printer can show both answers
as `#:X` because our tables own otherwise uninterned symbols.

Our [DEFPACKAGE](https://www.lispworks.com/documentation/HyperSpec/Body/m_defpkg.htm)
experiment requires keyword names, `(:use :cl)` and optional keyword
exports. It omits shadowing, imports, nicknames and conflict resolution.
[IN-PACKAGE](https://www.lispworks.com/documentation/HyperSpec/Body/m_in_pkg.htm)
here selects a table for subsequent reads in the direct session.
Try moving it *inside* the form whose symbols you hoped to change.

[Next · Loading one form at a time](69-loading.md) · [Contents](../README.md)
