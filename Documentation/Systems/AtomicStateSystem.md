# AtomicStateSystem

**`AtomicStateSystem`** is a simple system where states consist of single tokens. The rules consist of patterns on the
left that can match these states, and the arbitrary code on the right that creates a new state:

```wl
In[] := #["ExpressionsEventsGraph", VertexLabels -> Placed[Automatic, After]] & @
  SetReplaceTypeConvert[WolframModelEvolutionObject] @
    GenerateMultihistory[AtomicStateSystem[{n_ :> n + 1, n_ :> n - 1}], MaxGeneration -> 4][0]
```

<img src="/Documentation/Images/AtomicStateSystemExample.png"
     width="858.6"
     alt="Out[] = Graph[... 0 -> Rule 1 -> 1, 0 -> Rule 2 -> -1, 1 -> Rule 1 -> 2, <<26>>, -3 -> Rule 2 -> -4 ...]">

The right-hand sides of rules are evaluated the same way as in
[`ReplaceList`](https://reference.wolfram.com/language/ref/ReplaceList.html), and each result becomes a separate
successor state. In particular, [conditions](https://reference.wolfram.com/language/ref/Condition.html) such as
`n_ :> (n + 1 /; n < 2)` and `n_ :> With[{m = n + 1}, m /; m < 3]` work as usual, `n_ :> Sequence[n - 1, n + 1]`
produces two events with one output state each, and `Nothing` produces no events.

Note that spacelike separation is not possible in the `AtomicStateSystem`. As a result, branching due to overlaps of
different subsets of input tokens cannot occur. Branching can only occur due to multiple rules, multiple matches of the
same left-hand side (e.g., `h[a__, b__]`) or right-hand sides that produce multiple results (e.g., a `Sequence`).
