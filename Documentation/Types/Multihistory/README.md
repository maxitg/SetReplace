# Multihistory

**`Multihistory`** is a head used for [types](/Documentation/Types/README.md) representing an evaluation history of a
[computational system](/Documentation/Systems/README.md).

For example, for a [`MultisetSubstitutionSystem`](/Documentation/Systems/MultisetSubstitutionSystem.md),

```wl
In[] := GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxEvents -> 10] @ {1, 2, 3}
```

<img src="/Documentation/Images/MultisetMultihistory.png"
     width="426.6"
     alt="Out[] = Multihistory[... MultisetSubstitutionSystem v0 ...]">

You will be able to use [`properties`](/Documentation/Properties/README.md) to extract information about multihistories,
but we have not implemented any properties yet.

- [`AtomicStateSystem`](AtomicStateSystem0.md)
- [`HypergraphSubstitutionSystem`](HypergraphSubstitutionSystem0.md)
- [`MultisetSubstitutionSystem`](MultisetSubstitutionSystem0.md)
- [`TokenEventSystem`](TokenEventSystem0.md) &mdash; tokens and events of any system
