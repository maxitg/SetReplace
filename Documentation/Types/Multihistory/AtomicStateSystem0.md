# AtomicStateSystem Multihistory

[**`AtomicStateSystem`**](/Documentation/Systems/AtomicStateSystem.md) [`Multihistory`](README.md) object is returned by
[generators](/Documentation/Generators/README.md) of the
[`AtomicStateSystem`](/Documentation/Systems/AtomicStateSystem.md):

```wl
In[] := GenerateMultihistory[AtomicStateSystem[a_ :> a + 1], MaxEvents -> 10][0]
```

<img src="/Documentation/Images/AtomicStateMultihistory.png"
     width="378.6"
     alt="Out[] = Multihistory[... AtomicStateSystem v0 ...]">

It contains the rules and a [`TokenEventSystem` multihistory](TokenEventSystem0.md) with all states and events, to which
it can be [converted](/Documentation/TypeSystem/SetReplaceTypeConvert.md).

There are no properties implemented for it yet, however, it can also be converted to a
[WolframModelEvolutionObject](/Documentation/SymbolsAndFunctions/WolframModelAndWolframModelEvolutionObject/WolframModelAndWolframModelEvolutionObject.md)
for backwards compatibility.
