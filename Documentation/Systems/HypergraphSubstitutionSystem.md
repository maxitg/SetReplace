# HypergraphSubstitutionSystem

**`HypergraphSubstitutionSystem`** is a system whose states are hypergraphs: lists of hyperedges, which are in turn
lists of vertices. Its rules replace hyperedges that match their left-hand sides with the hyperedges on their right-hand
sides.

Vertices in the rules are placeholders. The same vertex of the left-hand side always matches the same vertex of the
state, and the vertices that only appear on the right-hand side are created by every event. For example, the rule
`{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}}` matches any two hyperedges of length two that start with the same vertex,
keeps the first one, and connects a new vertex to the first and the last vertices:

```wl
In[] := Normal @ Last[GenerateSingleHistory[
  HypergraphSubstitutionSystem[{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}}], MaxGeneration -> 1] @ {{a, b}, {a, c}}][
    "Expressions"]
Out[] = {{a, b}, {a, c}, {a, b}, {a, 1}, {c, 1}}
```

The first two hyperedges are the initial state, and the rest are the outputs of the only event. Created vertices are
named with the integers that follow the largest integer vertex of the initial state.

A single rule or a list of rules can be specified. Both the rules and the states can use hyperedges of any lengths.

The left-hand side of a rule should not be empty, and its hyperedges should be connected through shared vertices, as in
`{{1, 2}, {2, 3}}`. [libSetReplace](/libSetReplace) cannot match other left-hand sides, such as `{{1, 2}, {3, 4}}`, so
a message is issued for them.

`HypergraphSubstitutionSystem` supports [`MaxGeneration`](/Documentation/Generators/MaxGeneration.md),
[`MaxDestroyerEvents`](/Documentation/Generators/MaxDestroyerEvents.md) and
[`MaxEvents`](/Documentation/Generators/MaxEvents.md). Only spacelike-separated hyperedges can be matched together. The
match with the oldest hyperedges is always instantiated first.

The evaluation is done by [libSetReplace](/libSetReplace), the same C++ library that
[`WolframModel`](/Documentation/SymbolsAndFunctions/WolframModelAndWolframModelEvolutionObject/WolframModelAndWolframModelEvolutionObject.md)
uses, so `GenerateMultihistory` creates the same events as `WolframModel` with
`"EventSelectionFunction" -> "MultiwaySpacelike"` and
`"EventOrderingFunction" -> {"OldestEdge", "RuleOrdering", "RuleIndex"}`. It is much faster than the equivalent
[`MultisetSubstitutionSystem`](MultisetSubstitutionSystem.md).
