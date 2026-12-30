# MultisetSubstitutionSystem Multihistory

[**`MultisetSubstitutionSystem`**](/Documentation/Systems/MultisetSubstitutionSystem.md) [`Multihistory`](README.md)
object is returned by [generators](/Documentation/Generators/README.md) of the
[`MultisetSubstitutionSystem`](/Documentation/Systems/MultisetSubstitutionSystem.md):

```wl
In[] := GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxEvents -> 10] @ {1, 2, 3}
```

<img src="/Documentation/Images/MultisetMultihistory.png"
     width="426.6"
     alt="Out[] = Multihistory[... MultisetSubstitutionSystem v0 ...]">

It contains the rules and a [`TokenEventSystem` multihistory](TokenEventSystem0.md) with all tokens and events, to which
it can be [converted](/Documentation/TypeSystem/SetReplaceTypeConvert.md).

There are no properties implemented for it yet, however, it can also be converted to a
[WolframModelEvolutionObject](/Documentation/SymbolsAndFunctions/WolframModelAndWolframModelEvolutionObject/WolframModelAndWolframModelEvolutionObject.md)
for backwards compatibility.
