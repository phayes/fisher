# Principles

[Contributor guide](index.md)

Read this page first. The other guides give the detail; when they are silent or
seem to pull in different directions, follow these.

1. **A caller can use it without reading the code.** A doc comment says what
   the function returns, what to pass, and what to know about the result, in
   that order, and then stops.

2. **Correct beats short.** Never drop or soften a precondition, an edge case,
   or a limit to save a line. Before rewriting a comment, list the facts the old
   text states; afterwards, check that each one is still there and that every
   new sentence is true of the code.

3. **Promise only what WGSL guarantees or what you tested, and say which.**
   WGSL lets a GPU round either way, flush subnormals, and return either sign
   of zero. A bound you measured is "observed on" the adapters you ran, not
   guaranteed.

4. **Leave out how it works.** Storage layout, algorithm steps, and where
   barriers sit belong beside the code, in `//` comments. Put an internal
   detail in a doc comment only when the caller needs it to use the function
   correctly.

5. **Every test can fail.** Expected values come from somewhere other than the
   code under test: a literal, a closed form, or a reference implementation.

6. **Use the standard scope line.** Write "Workgroup collective; compute stage
   only." or "Invocation-local; available in all shader stages.", so a reader
   can find it at a glance in every function.

7. **Record platform defects; never work around them.** Note the defect on the
   affected function and on the [known issues](../known_issues.md) page. Do not
   weaken the contract or change a test's expected value to hide it.

8. **Functions that work together get a module example.** Show the sequence
   in the module introduction, and keep it honest with a test or a compiled
   fixture.

9. **Reuse what exists.** Import a library function instead of copying it, and
   do not wrap a WGSL builtin in a function that adds nothing.

10. **Port only code whose licence you have checked at its source.** Keep the
    required attribution. If the licence is unclear, leave the code out.
