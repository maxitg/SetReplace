# TokenEventGraph

**`TokenEventGraph`** yields the bipartite graph of all tokens and events in a
[`Multihistory`](/Documentation/Types/Multihistory/README.md). It has an edge from each token to every event that takes
it as an input and from each event to every token it creates:

```wl
In[] := multihistory = GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} /; a < b :> {a + b}]] @ {1, 2, 3};
TokenEventGraph[VertexLabels -> Automatic] @ multihistory
```

<img src="/Documentation/Images/TokenEventGraphExample.png"
     width="475.2"
     alt="Out[] = Graph[...
       {1, 2} -> {3 (* gen 1 *)},
       {1, 3 (* init *)} -> {4},
       {2, 3 (* init *)} -> {5},
       {1, 5} -> {6},
       {2, 4} -> {6}
     ...]">

Tokens and events are arranged in layers corresponding to their
[generations](/Documentation/Generators/MaxGeneration.md). The vertices are `MultihistoryToken[n]` and
`MultihistoryEvent[n]`, where `n` is the index of a token or an event.

It can also be used as `TokenEventGraph[multihistory, options]`.

## Options

`TokenEventGraph` accepts all options of [`Graph`](https://reference.wolfram.com/language/ref/Graph.html).

`VertexLabels -> Automatic` labels tokens with their content and events with their rule indices (if there is more than
one rule), and shows indices as tooltips.

The following strings in [`VertexLabels`](https://reference.wolfram.com/language/ref/VertexLabels.html) and
[`VertexStyle`](https://reference.wolfram.com/language/ref/VertexStyle.html) are replaced with the corresponding values
for each vertex:

- `"Index"` &mdash; the index of the token or the event
- `"Content"` &mdash; the token itself, or `inputs -> outputs` for events
- `"RuleIndex"` &mdash; the index of the rule used for the event (an empty string for tokens)
- `"Generation"` &mdash; the generation of the token or the event

```wl
In[] := TokenEventGraph[
  VertexStyle -> GrayLevel["Generation" / 2], VertexLabels -> Placed["Content", After]] @ multihistory
```

<img src="/Documentation/Images/TokenEventGraphCustomStyle.png"
     width="475.2"
     alt="Out[] = Graph[... same as above with vertices colored by generation and events labeled {1, 2} -> {3}, etc. ...]">

These strings also work in rules for specific vertices. For example, use
`VertexLabels -> (_ /; "Generation" === 1 -> "Index")` to only label the first generation, and
`VertexLabels -> (_MultihistoryEvent -> "Content")` to only label events.

## Hypergraphs

Tokens can be lists, such as hyperedges:

```wl
In[] := TokenEventGraph[VertexLabels -> Automatic] @
  GenerateMultihistory[MultisetSubstitutionSystem[{{x_, y_}, {y_, z_}} :> {{x, z}}]] @ {{1, 2}, {2, 3}, {3, 4}}
```

<img src="/Documentation/Images/TokenEventGraphHypergraph.png"
     width="461.4"
     alt="Out[] = Graph[...
       {{1, 2}, {2, 3}} -> {{1, 3}},
       {{2, 3}, {3, 4}} -> {{2, 4}},
       {{1, 2}, {2, 4}} -> {{1, 4}},
       {{1, 3}, {3, 4}} -> {{1, 4}}
     ...]">

[`Graph`](https://reference.wolfram.com/language/ref/Graph.html) would treat a list as multiple labels, so `"Content"`
yields such tokens in [`HoldForm`](https://reference.wolfram.com/language/ref/HoldForm.html) if used in a label.
