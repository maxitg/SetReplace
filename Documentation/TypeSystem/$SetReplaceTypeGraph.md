# $SetReplaceTypeGraph

**`$SetReplaceTypeGraph`** gives the [`Graph`](https://reference.wolfram.com/language/ref/Graph.html) showing
[types](/Documentation/Types/README.md) and [properties](/Documentation/Properties/README.md) defined in _SetReplace_
(including internal ones) and possible computation paths between them:

```wl
In[] := $SetReplaceTypeGraph
```

<img src="/Documentation/Images/$SetReplaceTypeGraph.png"
     width="633.6"
     alt="Out[] = Graph[...
       AtomicStateSystem v0 -> TokenEventSystem v0,
       AtomicStateSystem v0 -> WolframModelEvolutionObject v2,
       MultisetSubstitutionSystem v0 -> TokenEventSystem v0,
       MultisetSubstitutionSystem v0 -> WolframModelEvolutionObject v2,
       HypergraphSubstitutionSystem v0 -> TokenEventSystem v0,
       HypergraphSubstitutionSystem v0 -> WolframModelEvolutionObject v2
     ...]">

It is a [`Graph`](https://reference.wolfram.com/language/ref/Graph.html) representation of a directed hypergraph with
types and properties as vertices and implementations of translations and properties as edges.

Vertex heads are either [`SetReplaceType`](SetReplaceType.md), [`SetReplaceProperty`](SetReplaceProperty.md) or
[`SetReplaceMethodImplementation`](SetReplaceMethodImplementation.md).
