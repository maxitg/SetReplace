# TokenEventSystem Multihistory

**`TokenEventSystem`** [`Multihistory`](README.md) object contains only tokens and events. It does not depend on the
[system](/Documentation/Systems/README.md) that created them, so [properties](/Documentation/Properties/README.md) that
only need tokens and events can be implemented once for all systems.

It is not returned by [generators](/Documentation/Generators/README.md). Instead,
[`Multihistory`](README.md) objects of other systems contain it, and can be
[converted](/Documentation/TypeSystem/SetReplaceTypeConvert.md) to it:

```wl
In[] := SetReplaceTypeConvert[TokenEventSystem] @
  GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxEvents -> 10] @ {1, 2, 3}
```

<img src="/Documentation/Images/TokenEventMultihistory.png"
     width="375.6"
     alt="Out[] = Multihistory[... TokenEventSystem v0 ...]">

The rules are not included, so it is not possible to convert it back.

It is implemented as an [`Association`](https://reference.wolfram.com/language/guide/Associations.html) of lists with
the contents of tokens, and the rule index, inputs, outputs, and the generation of each event. It also contains the
termination reason.
