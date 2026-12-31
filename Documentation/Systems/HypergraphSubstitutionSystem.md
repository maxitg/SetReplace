# HypergraphSubstitutionSystem

States of the **`HypergraphSubstitutionSystem`** are hypergraphs, i.e., lists of hyperedges, each of which is a list of
vertices. Its rules replace hyperedges matching their left-hand sides with the hyperedges on their right-hand sides.

Vertices in the rules are placeholders. Each vertex on the left-hand side can match any vertex of the state, as long as
it is the same one everywhere in the rule. Vertices that are only on the right-hand side are created by each event. For
example, the following rule matches any pair of hyperedges that start with the same vertex, keeps the first one, and
replaces the second one with two hyperedges connected through a new vertex:

```wl
In[] := #["ExpressionsEventsGraph", VertexLabels -> Placed[Automatic, After]] & @
  SetReplaceTypeConvert[WolframModelEvolutionObject] @
    GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {4, 3}}],
                         MaxGeneration -> 1] @ {{a, b}, {a, c}}
```

<img src="/Documentation/Images/HypergraphSubstitutionSystemExample.png"
     width="484.8"
     alt="Out[] = Graph[...
       {{a, b}, {a, c}} -> {{a, b}, {a, 1}, {1, c}},
       {{a, c}, {a, b}} -> {{a, c}, {a, 2}, {2, b}}
     ...]">

Any expressions can be used as vertices. The ones created by events are named with the smallest positive integers that
are not in the initial state. A list of rules can be used instead of a single one, and hyperedges can have any number of vertices.

`HypergraphSubstitutionSystem` supports
[`MaxGeneration`](/Documentation/Generators/MaxGeneration.md) and
[`MaxDestroyerEvents`](/Documentation/Generators/MaxDestroyerEvents.md)
for event selection, and [`MaxEvents`](/Documentation/Generators/MaxEvents.md) as a stopping condition. Only a single
event order `{"ReverseSortedInputTokenIndices", "InputTokenIndices", "RuleIndex"}` is implemented at the moment. It
means that events happen in the order in which the newest of their inputs were created.

The same rules can be used in [`MultisetSubstitutionSystem`](MultisetSubstitutionSystem.md) after converting them with
[`ToPatternRules`](/Documentation/SymbolsAndFunctions/ToPatternRules.md). However,
`HypergraphSubstitutionSystem` is much faster because it is implemented in [C++](/libSetReplace).
