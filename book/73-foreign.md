# 73. How big is an integer?

We've just carried a value from one Lisp process to another.
Now I'd like to send one to a program that has never heard
of our tags. We'll call a single C function, `abs`, and ask
it to send back a nonnegative integer.

Why go outside Lisp to compute an absolute value? We
could write the guest function in one line. That's just
what I like about this example. We can settle the question
of what the arithmetic ought to do before we let the two
implementations anywhere near each other.

```lisp
(list (foreign-abs -42) (foreign-abs 0) (foreign-abs 7))
; foreign => (42 0 7)
```

Run the `foreign` examples on the bounded machine. Feed the program
to the VM on standard input.

```sh
echo '(foreign-abs -42)' | sbcl --script run.lisp heap copy 256
```

Write down what each participant thinks is being passed
for the first call. The guest programmer wrote the number
-42. The VM has an integer word, complete with the two
tag bits from Chapter 21. The C function expects a signed
integer in the representation used by the C compiler.
These last two things can both look like perfectly good
integers in the host debugger.

## Predict the wrong answer

The argument -42 lives in the machine as -168. If we pass the
word directly and tag the result, our guest sees 168. If we
*also* forget to tag the result, the guest sees 42. Two mistakes
just passed the test.

Now ask for the absolute value of 1,000,000,000. The number fits
in a signed 32-bit C `int` on our lab machine. Its tagged word
doesn't. You can expose the mistake without ever calling C on an
out-of-range value by checking the argument first.

```lisp
(foreign-abs -1000000000)
; foreign => 1000000000
```

Find the declaration in [live.lisp](../src/live.lisp). We use
[SBCL's foreign interface](https://www.sbcl.org/manual/#Foreign-Function-Interface)
to declare the signature once. Follow the primitive in
[words.lisp](../src/words.lisp) across the boundary.

1. `word-integer` checks the tag and removes it. A pair with a
   perfectly ordinary numeric address fails here.
2. Check the mathematical value against the symmetric range
   -2147483647 through 2147483647. Why exclude one representable
   input? The positive result of [C abs](https://www.man7.org/linux/man-pages/man3/abs.3.html)
   for the most negative integer cannot be represented in that type.
3. Make the call. Tag the returned integer once.

## Lab · What has to cross?

Try a pair and the excluded endpoint. Locate the two different
checks that reject them. Next design a call that takes a string.
Who owns the buffer? May a callback allocate? If the collector moves
a pair while foreign code holds its address, how will it find out?
Our one integer operation avoids each of those questions.

We can now write a rather precise shopping list for the last part.
We want character input, interned symbol identity, arithmetic,
pairs, a way to report failure and a machine that executes
instructions. No C arithmetic is necessary. For each of those
services, decide which side will own the representation. In
particular, how much help can we give a reader before we've
quietly written the reader ourselves?

[Next · Reading our own source](74-guest-reader.md) · [Contents](../README.md)
