###### [Symbols and Functions](/README.md#symbols-and-functions) > [WolframModel and WolframModelEvolutionObject](../WolframModelAndWolframModelEvolutionObject.md) > [Properties](../WolframModelAndWolframModelEvolutionObject.md#properties) >

# States

These are the properties used to extract states at a particular moment in the evolution. They always return lists, but
in the examples below, we plot them for clarity.

**`"FinalState"`** (aka -1) yields the state obtained after all replacements of the evolution have been made:

```wl
In[] := HypergraphPlot @ WolframModel[{{1, 2, 3}, {4, 5, 6}, {1, 4}} ->
   {{2, 7, 8}, {3, 9, 10}, {5, 11, 12}, {6, 13, 14}, {8, 12}, {11,
     10}, {13, 7}, {14, 9}},
  {{1, 1, 1}, {1, 1, 1}, {1, 1}, {1, 1}, {1, 1}}, 6, "FinalState"]
```

<img src="/Documentation/Images/FinalStatePlot.png"
     width="478"
     alt="Out[] = Graphics[...
       320 hyperedges form a roughly symmetric mesh with large openings on the left and right and smaller openings in
       the center
     ...]">

**`"InitialState"`** yields the state before any replacements are made, i.e., the outputs of the initial event:

```wl
In[] := WolframModel[{{1, 2, 3}, {4, 5, 6}, {1, 4}} ->
   {{2, 7, 8}, {3, 9, 10}, {5, 11, 12}, {6, 13, 14}, {8, 12}, {11,
     10}, {13, 7}, {14, 9}},
  {{1, 1, 1}, {1, 1, 1}, {1, 1}, {1, 1}, {1, 1}}, 6, "InitialState"]
Out[] = {{1, 1, 1}, {1, 1, 1}, {1, 1}, {1, 1}, {1, 1}}
```

**`"StatesList"`** yields the list of states at each generation:

```wl
In[] := HypergraphPlot /@ WolframModel[{{1, 2, 3}, {4, 5, 6}, {1, 4}} ->
   {{2, 7, 8}, {3, 9, 10}, {5, 11, 12}, {6, 13, 14}, {8, 12}, {11,
     10}, {13, 7}, {14, 9}},
  {{1, 1, 1}, {1, 1, 1}, {1, 1}, {1, 1}, {1, 1}}, 6, "StatesList"]
```

<img src="/Documentation/Images/StatesListPlot.png"
     width="746"
     alt="Out[] = {
       Graphics[... generation 0, five hyperedges at one vertex ...],
       <<5>>,
       Graphics[... generation 6, the same mesh of 320 hyperedges shown by &quot;FinalStatePlot&quot; ...]
     }">

This is identical to using the **`"Generation"`** property mapped over all generations:

```wl
In[] := HypergraphPlot /@ (WolframModel[{{1, 2, 3}, {4, 5, 6}, {1, 4}} ->
       {{2, 7, 8}, {3, 9, 10}, {5, 11, 12}, {6, 13, 14}, {8, 12}, {11,
          10}, {13, 7}, {14, 9}},
      {{1, 1, 1}, {1, 1, 1}, {1, 1}, {1, 1}, {1, 1}}, 6][
     "Generation", #] &) /@ Range[0, 6]
```

<img src="/Documentation/Images/StatesListPlot.png"
     width="746"
     alt="Out[] = {
       Graphics[... generation 0, five hyperedges at one vertex ...],
       <<5>>,
       Graphics[... generation 6, the same mesh of 320 hyperedges shown by &quot;FinalStatePlot&quot; ...]
     }">

In fact, the `"Generation"` property can be omitted and the index of the generation can be used directly:

```wl
In[] := HypergraphPlot /@ WolframModel[{{1, 2, 3}, {4, 5, 6}, {1, 4}} ->
    {{2, 7, 8}, {3, 9, 10}, {5, 11, 12}, {6, 13, 14}, {8, 12}, {11,
      10}, {13, 7}, {14, 9}},
   {{1, 1, 1}, {1, 1, 1}, {1, 1}, {1, 1}, {1, 1}}, 6] /@ Range[0, 6]
```

<img src="/Documentation/Images/StatesListPlot.png"
     width="746"
     alt="Out[] = {
       Graphics[... generation 0, five hyperedges at one vertex ...],
       <<5>>,
       Graphics[... generation 6, the same mesh of 320 hyperedges shown by &quot;FinalStatePlot&quot; ...]
     }">

Generation 0 is usually the same as `"InitialState"`. However, events with no inputs, such as the events of the rule
`{} -> {{1}}`, also have generation 0, so their outputs are in generation 0 but not in the initial state:

```wl
In[] := With[{evolution = WolframModel[<|"PatternRules" -> {} :> {{1}}|>, {{2}}, <|"MaxEvents" -> 2|>]},
  {evolution["InitialState"], evolution[0]}]
Out[] = {{{2}}, {{2}, {1}, {1}}}
```

`"StatesList"` shows a compressed version of the evolution. To see how the state changes with each applied replacement,
use **`"AllEventsStatesList"`**:

```wl
In[] := HypergraphPlot /@ WolframModel[{{1, 2, 3}, {4, 5, 6}, {1, 4}} ->
   {{2, 7, 8}, {3, 9, 10}, {5, 11, 12}, {6, 13, 14}, {8, 12}, {11,
     10}, {13, 7}, {14, 9}},
  {{1, 1, 1}, {1, 1, 1}, {1, 1}, {1, 1}, {1, 1}}, 3,
  "AllEventsStatesList"]
```

<img src="/Documentation/Images/AllEventsStatesListPlot.png"
     width="746"
     alt="Out[] = {
       Graphics[... initial state with five hyperedges at one vertex ...],
       <<6>>,
       Graphics[... State after event 7 with 40 hyperedges. Each successive plot shows one replacement. ...]
     }">

Finally, to see a state after a specific event, use **`"StateAfterEvent"`** (aka `"SetAfterEvent"`):

```wl
In[] := HypergraphPlot @ WolframModel[{{1, 2, 3}, {4, 5, 6}, {1, 4}} ->
    {{2, 7, 8}, {3, 9, 10}, {5, 11, 12}, {6, 13, 14}, {8, 12}, {11,
      10}, {13, 7}, {14, 9}},
   {{1, 1, 1}, {1, 1, 1}, {1, 1}, {1, 1}, {1, 1}}, 6][
  "StateAfterEvent", 42]
```

<img src="/Documentation/Images/StateAfterEventPlot.png"
     width="478"
     alt="Out[] = Graphics[...
       215 hyperedges after event 42 form an uneven mesh, with larger openings on one side than in the
       complete-generation plots
     ...]">

`"StateAfterEvent"` is equivalent to taking a corresponding part in `"AllEventsStatesList"`, but it is much faster to
compute than the entire list.
