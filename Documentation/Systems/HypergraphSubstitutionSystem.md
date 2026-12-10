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
[`MaxDestroyerEvents`](/Documentation/Generators/MaxDestroyerEvents.md),
[`MaxEvents`](/Documentation/Generators/MaxEvents.md) and `TokenDeduplication` (see below). Only spacelike-separated
hyperedges can be matched together. The match with the oldest hyperedges is always instantiated first.

The evaluation is done by [libSetReplace](/libSetReplace), the same C++ library that
[`WolframModel`](/Documentation/SymbolsAndFunctions/WolframModelAndWolframModelEvolutionObject/WolframModelAndWolframModelEvolutionObject.md)
uses, so `GenerateMultihistory` creates the same events as `WolframModel` with
`"EventSelectionFunction" -> "MultiwaySpacelike"` and
`"EventOrderingFunction" -> {"OldestEdge", "RuleOrdering", "RuleIndex"}`. It is much faster than the equivalent
[`MultisetSubstitutionSystem`](MultisetSubstitutionSystem.md).

## Token deduplication

With `TokenDeduplication -> "SameContext"`, `GenerateMultihistory` returns a multihistory in which some events have
hyperedges that already exist as their outputs instead of new ones. An event gets existing hyperedges if they make the
same state as its outputs would: they are the outputs with the created vertices named as vertices that no other
hyperedge of the state has, and the other hyperedges of the state are the same. The existing hyperedges can be the
inputs of the event (the state is the same again), or the inputs or the outputs of another event that has the same other
hyperedges next to it. Everything that follows the event is then the same as what follows the existing hyperedges, so it
is not generated again.

For example, the following rule replaces the vertex between two hyperedges with a new one. In a triangle, no other
hyperedge has that vertex, so the outputs of every event are its inputs, and the multihistory, which has 243 hyperedges
after 4 generations without deduplication, only has the 3 initial ones:

```wl
In[] := Normal /@ Last[GenerateMultihistory[
    HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}}], TokenDeduplication -> "SameContext"] @
  {{1, 2}, {2, 3}, {3, 1}}][[{"Expressions", "EventInputs", "EventOutputs"}]]
Out[] = <|"Expressions" -> {{1, 2}, {2, 3}, {3, 1}}, "EventInputs" -> {{}, {1, 2}, {3, 1}, {2, 3}},
  "EventOutputs" -> {{1, 2, 3}, {1, 2}, {3, 1}, {2, 3}}|>
```

With `TokenDeduplication -> "Alternatives"`, events also share hyperedges if the states they make are different. An
output of an event is an existing hyperedge of the same generation with the same contents if the events that made the
two can never happen in the same history, so that the two never exist at the same time. Vertices created by such events
get the same names where that makes the contents the same. Such a hyperedge has several creator events, and which other
hyperedges it can be matched with depends on the creator. In addition, an event returns to an earlier state even if that
state was not made by a single event: it is found by going back from the inputs of the event one event at a time.

For example, the following rules make `{1, 3}` and `{3, 2}` from `{1, 2}` in two ways, with three events each. The two
ways share their last two hyperedges (6 and 7), and everything that follows them:

```wl
In[] := Normal /@ Last[GenerateMultihistory[
    HypergraphSubstitutionSystem[{
      {{1, 2}} -> {{1, 3, 3}, {3, 2, 2}}, {{1, 2}} -> {{1, 3, 3, 3}, {3, 2, 2, 2}},
      {{1, 2, 2}} -> {{1, 2}}, {{1, 2, 2, 2}} -> {{1, 2}}}],
    MaxGeneration -> 2, TokenDeduplication -> "Alternatives"] @ {{1, 2}}][[
  {"Expressions", "EventInputs", "EventOutputs"}]]
Out[] = <|"Expressions" -> {{1, 2}, {1, 3, 3}, {3, 2, 2}, {1, 3, 3, 3}, {3, 2, 2, 2}, {1, 3}, {3, 2}},
  "EventInputs" -> {{}, {1}, {1}, {2}, {3}, {4}, {5}}, "EventOutputs" -> {{1}, {2, 3}, {4, 5}, {6}, {7}, {6}, {7}}|>
```

After 8 generations this multihistory has 91 hyperedges instead of 681. Finding out whether hyperedges with several
creators can be matched together, and whether events can never happen in the same history, sometimes requires a search,
so the evaluation can take longer than without deduplication if few hyperedges are shared.

Events are instantiated generation by generation with either setting, and `MaxDestroyerEvents` cannot be used.
