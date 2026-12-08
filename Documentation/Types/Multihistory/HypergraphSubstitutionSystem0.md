# HypergraphSubstitutionSystem Multihistory

[**`HypergraphSubstitutionSystem`**](/Documentation/Systems/HypergraphSubstitutionSystem.md) [`Multihistory`](README.md)
object is returned by [generators](/Documentation/Generators/README.md) of the
[`HypergraphSubstitutionSystem`](/Documentation/Systems/HypergraphSubstitutionSystem.md):

```wl
In[] := multihistory = GenerateMultihistory[
  HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 3}}], MaxGeneration -> 2] @ {{1, 2}, {2, 3}, {3, 4}};
```

It is implemented as an [`Association`](https://reference.wolfram.com/language/guide/Associations.html) of
[data structures](https://reference.wolfram.com/language/ref/DataStructure.html) with the same layout as in the
[`MultisetSubstitutionSystem` `Multihistory`](MultisetSubstitutionSystem0.md): the rules, the termination reason, the
hyperedges, and the rule indices, inputs, outputs and generations of the events. The first event is the initial one: it
has rule index 0 and no inputs, and its outputs are the initial state:

```wl
In[] := Normal /@ Last[multihistory]
Out[] = <|"Rules" -> {{{1, 2}, {2, 3}} -> {{1, 3}}},
          "TerminationReason" -> "Complete",
          "Expressions" -> {{1, 2}, {2, 3}, {3, 4}, {1, 3}, {2, 4}, {1, 4}, {1, 4}},
          "EventRuleIndices" -> {0, 1, 1, 1, 1},
          "EventInputs" -> {{}, {1, 2}, {2, 3}, {1, 5}, {4, 3}},
          "EventOutputs" -> {{1, 2, 3}, {4}, {5}, {6}, {7}},
          "EventGenerations" -> {0, 1, 1, 2, 2},
          "MaxGeneration" -> 2,
          "MaxDestroyerEvents" -> Infinity|>
```

`"MaxGeneration"` is the generation up to which the multihistory describes the evolution. If the evaluation runs out of
matches, it is the generation after the last one, because there are no events in that generation either.

The object does not keep a handle to the libSetReplace object that was used to generate it. It only contains
expressions, so it can be saved to a notebook or a file and used in a different kernel.

It can be [converted](/Documentation/TypeSystem/SetReplaceTypeConvert.md) to a
[`MultisetSubstitutionSystem` `Multihistory`](MultisetSubstitutionSystem0.md) with the equivalent pattern rules, which
is how the [properties](/Documentation/Properties/README.md) implemented for multiset multihistories are computed for
it, and to a
[`WolframModelEvolutionObject`](/Documentation/SymbolsAndFunctions/WolframModelAndWolframModelEvolutionObject/WolframModelAndWolframModelEvolutionObject.md):

```wl
In[] := SetReplaceTypeConvert[WolframModelEvolutionObject][multihistory]["AllEventsList"]
Out[] = {{1, {1, 2} -> {4}}, {1, {2, 3} -> {5}}, {1, {1, 5} -> {6}}, {1, {4, 3} -> {7}}}
```
