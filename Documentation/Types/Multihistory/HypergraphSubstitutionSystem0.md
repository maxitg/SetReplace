# HypergraphSubstitutionSystem Multihistory

[**`HypergraphSubstitutionSystem`**](/Documentation/Systems/HypergraphSubstitutionSystem.md) [`Multihistory`](README.md)
object is returned by [generators](/Documentation/Generators/README.md) of the
[`HypergraphSubstitutionSystem`](/Documentation/Systems/HypergraphSubstitutionSystem.md):

```wl
In[] := GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 3}}]] @
  {{1, 2}, {2, 3}, {3, 4}}
```

<img src="/Documentation/Images/HypergraphMultihistory.png"
     width="448.2"
     alt="Out[] = Multihistory[... HypergraphSubstitutionSystem v0 ...]">

It contains the rules and a [`TokenEventSystem` multihistory](TokenEventSystem0.md) with all hyperedges and events, to
which it can be [converted](/Documentation/TypeSystem/SetReplaceTypeConvert.md).

There are no properties implemented for it yet, however, it can also be converted to a
[WolframModelEvolutionObject](/Documentation/SymbolsAndFunctions/WolframModelAndWolframModelEvolutionObject/WolframModelAndWolframModelEvolutionObject.md)
for backwards compatibility.
