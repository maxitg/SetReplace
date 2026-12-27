###### [Symbols and Functions](/README.md#symbols-and-functions) > Utility Functions >

# PatternLengthBounds

**`PatternLengthBounds`** gives a lower and an upper bound on the
[`Length`](https://reference.wolfram.com/language/ref/Length.html) of the expressions that match a pattern:

```wl
In[] := PatternLengthBounds[{x_, y__, z___}]
Out[] = {2, Infinity}
```

The bounds are not always tight, but no expression that matches the pattern has a length outside of them, except where
the Wolfram Language pattern matcher has weeds. For example, it matches `{Except[1] | PatternSequence[_, _]}` to `{}`,
although each alternative takes one or two elements.

[`MultisetSubstitutionSystem`](/Documentation/Systems/MultisetSubstitutionSystem.md) uses the bounds to skip the subsets
of tokens that are too small or too large for its rules. For example, a rule with this input can only match pairs of
tokens:

```wl
In[] := PatternLengthBounds[{a_, b_} /; a < b]
Out[] = {2, 2}
```

The bounds of [`Alternatives`](https://reference.wolfram.com/language/ref/Alternatives.html) include the bounds of each
alternative:

```wl
In[] := PatternLengthBounds[{_} | {_, _, _}]
Out[] = {1, 3}
```

Pattern constructs such as [`Optional`](https://reference.wolfram.com/language/ref/Optional.html) and
[`Repeated`](https://reference.wolfram.com/language/ref/Repeated.html) can match several lengths:

```wl
In[] := PatternLengthBounds[{x_, y_ : 0, Repeated[z_, {2, 3}]}]
Out[] = {3, 5}
```

Other expressions in a list match a single element:

```wl
In[] := PatternLengthBounds[{v[a_], v[b_, c__]}]
Out[] = {2, 2}
```

A `` System` `` symbol added after Wolfram Language 15.0 is an exception: it might be a new pattern construct, so it
counts as any number of elements, both on its own and as the innermost head of an expression, such as `s` in `s[x]` and
`s[options][x]`.

If the lower bound is `Infinity` or larger than the upper bound, as in `{Infinity, 0}`, no expression matches the
pattern:

```wl
In[] := PatternLengthBounds[{Alternatives[]}]
Out[] = {Infinity, 0}
```

Patterns of expressions other than lists are not supported yet, so they get the bounds that hold for any expression,
even where tighter ones exist. For example, every expression that matches `f[x_]` has length 1:

```wl
In[] := PatternLengthBounds[f[x_]]
Out[] = {0, Infinity}
```

As with the patterns in [`MatchQ`](https://reference.wolfram.com/language/ref/MatchQ.html), the argument of
`PatternLengthBounds` is evaluated before the bounds are computed, unless it is wrapped in
[`HoldPattern`](https://reference.wolfram.com/language/ref/HoldPattern.html). `PatternLengthBounds` itself does not
evaluate any part of the pattern.
