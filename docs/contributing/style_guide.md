# Style guide

[Contributor guide](index.md)

How to write comments and documentation in Nibe.

## Public Comments

Use `///` comments for public comments on the function or struct. 

A doc comment answers three questions: what does this do, what must I pass,
and what should I know about the result. Exclude implementation details.

Be sure to include preconditions, edge-case results, overflow and rounding behavior, 
the execution scope (if applicable), and any known-issues. Keep these brief and informative. 

If another function or a WGSL builtin suits a nearby case better, point to it in a sentence.

Explain parameters in prose, this can be omitted when it's very obvious. Give
every parameter whose meaning is not obvious from its name a sentence saying
what it is, its units or range, and how it relates to the other parameters.

### Write type-specific paragraphs

Wrap a paragraph that applies to only some types in `{% if %}`, so it appears
only under those variants:

```jinja2
/// Returns `value` rounded down to a multiple of `alignment`.
{%- if t.lanes > 1 %}
///
/// Rounds each component to the matching component of `alignment`.
{%- endif %}
///
```

Don't append a type-specific sentence to a shared paragraph.

## Module level documentation

Every module should have top-level documentation using `//!`. 

It can be brief for modules that are merely collections of functions. 

When a module's functions only make sense in combination, such as creating a generator and drawing from it, or encoding and decoding, give the module introduction a short example in a `wesl` code block. 

## Private comments

Use `//` for internal developer focused comments. For more complex functions, document the overall idea of how something is architected. On simple functions skip it. License notifications go here. 

For more complex functions, also document inline in the code instead, and break up larger functions into small sections separated by a comment that very briefly says what it does.

## Writing Guidance:

- **Lead with use.** The first sentence of a `///` comment says what the
  function returns or changes. The first sentence of a `//!` introduction says
  what the module is for.

- **Avoid dense multi-sentence prose**. Instead, break it up into easily readable
  sentences, and use lists for parallel facts.

## Code and math

Use backticks for things like function names, module names, literals, constants etc. 

Write equations in GitHub's math syntax, so they render both on GitHub and in
the book:
- Use ``$`...`$`` for inline equations, for example ``$`2^{32}`$``.
- Use a fenced code block tagged `math` for block equations:

  ````markdown
  ```math
  w_i \propto \max\left(|n_i|^{p},\ m\right)
  ```
  ````

Write the TeX as is, without escaping backslashes. Avoid GitHub's `$...$` and
`$$...$$` forms: the book's Markdown parser changes their contents.

## Describe current behavior

Keep documentation about the current behavior. Nibe is in greenfield
development: update examples and contracts when behavior changes instead of
adding migration notes. Planned work belongs in the [roadmap](../dev/roadmap.md).
