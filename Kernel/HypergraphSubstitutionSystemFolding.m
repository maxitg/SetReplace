Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["hypergraphUnfolding"]
PackageScope["foldedHypergraphHistory"]

(* Unfold *)

declareRawProperty[unfoldHypergraph, SetReplaceType[HypergraphSubstitutionSystem, 0], Unfold];

(* Options are only given as rules, as in deduplicateHypergraphTokens. *)

unfoldHypergraph[opts : (_Rule | _RuleDelayed) ...][object : Multihistory[_, data_]] :=
  unfoldHypergraph[data["MaxGeneration"], opts][object];

declareMessage[
  General::notGeneratedGeneration,
  "The multihistory in `expr` cannot be unfolded up to generation `generation`. It only describes the evolution up " <>
  "to generation `multihistoryGeneration`, because `reason`."];

declareMessage[
  General::infiniteUnfolding,
  "The unfolding of the multihistory in `expr` is infinite, so the generation should be specified."];

(* The number of states allGenerationsCheck can use. *)
$unfoldMaxStateCount = 10000;

declareMessage[
  General::invalidUniqueVertices, "The value `value` of \"UniqueVertices\" in `expr` should be True or False."];

unfoldHypergraph[maxGeneration : Except[_Rule | _RuleDelayed], opts : (_Rule | _RuleDelayed) ...][
    Multihistory[_, data_]] := ModuleScope[
  checkIfKnownOptions[Unfold, {opts}];
  uniqueVerticesQ = OptionValue[Unfold, {opts}, "UniqueVertices"];
  If[!BooleanQ[uniqueVerticesQ], throw[Failure["invalidUniqueVertices", <|"value" -> uniqueVerticesQ|>]]];
  checkGeneration[maxGeneration];
  (* A deduplication that is valid up to a generation can become not valid later, in which case the unfolding would
     have other events than the multihistory generated up to maxGeneration. *)
  If[maxGeneration > data["MaxGeneration"],
    check = allGenerationsCheck[data, $unfoldMaxStateCount];
    If[check["Valid"] =!= True,
      throw[Failure[
        "notGeneratedGeneration",
        <|"multihistoryGeneration" -> data["MaxGeneration"],
          "generation" -> maxGeneration,
          "reason" -> check["Reason"]|>]]
    ];
    If[maxGeneration === Infinity && check["InfiniteQ"], throw[Failure["infiniteUnfolding", <||>]]];
  ];
  unfolding = hypergraphUnfoldingLists[data, maxGeneration];
  unfoldedHypergraphHistory[
    data,
    Append[
      unfolding,
      "Expressions" -> If[uniqueVerticesQ,
        uniqueVertexHyperedges[data, unfolding]
      ,
        Normal[data["Expressions"]][[unfolding["TokenFoldedTokens"]]]
      ]],
    maxGeneration]
];

unfoldedHypergraphHistory[data_, unfolding_, maxGeneration_] := hypergraphHistory[
  data["Rules"],
  (* The same value as GenerateMultihistory stores, unless the last events are exactly at maxGeneration. *)
  Min[Replace[maxGeneration, Except[Infinity] :> Floor[maxGeneration]], Max[unfolding["EventGenerations"]] + 1],
  data["MaxDestroyerEvents"],
  data["TerminationReason"],
  unfolding["Expressions"],
  Normal[data["EventRuleIndices"]][[unfolding["EventFoldedEvents"]]],
  unfolding["EventInputs"],
  unfolding["EventOutputs"],
  unfolding["EventGenerations"]];

unfoldHypergraph[___][_] := throw[Failure["unexpectedArguments", <||>]];

(* Unfolds the tokens and events, for which the rules are not used. The order is the one that libSetReplace uses in
   generateHypergraphSubstitutionSystem: lists of tokens are compared by elements first, and by lengths if one starts
   with the other. *)

hypergraphUnfoldingLists[data_, maxGeneration_] := With[{
    maxInputCount = Max[Length /@ Normal[data["EventInputs"]], 0]},
  unfoldingLists[data, maxGeneration, {PadRight[Sort[#1], maxInputCount], PadRight[#1, maxInputCount], #2} &]
];

(* Names the vertices of the unfolding as libSetReplace does, in which every event creates its own vertices. The
   hyperedges of a folded history do not say which vertices of the outputs of an event it creates, because a created
   vertex can have the name of a vertex of its inputs that no longer exists. That is read from the rules: the
   vertices of the outputs of a rule that are not in its inputs. The other vertices get the names that the vertices of
   the inputs have in the instance of the event. *)

declareMessage[
  General::inconsistentUnfoldedEvent,
  "The unfolding in `expr` has an event of generation `generation` in which hyperedges `outputs` are not the " <>
  "outputs of the rule `rule` for the inputs `inputs`, so the deduplication is not valid."];

uniqueVertexHyperedges[data_, unfolding_] := ModuleScope[
  foldedHyperedges = Normal @ data["Expressions"];
  foldedInputs = Normal @ data["EventInputs"];
  foldedOutputs = Normal @ data["EventOutputs"];
  foldedRuleIndices = Normal @ data["EventRuleIndices"];
  (* For every vertex of the outputs of every rule, 0 if it is in the inputs, and the index of the created vertex
     otherwise. *)
  createdVertexIndices = Function[{rule}, With[{
      created = DeleteDuplicates @ DeleteCases[
        Catenate[Last[rule]], Alternatives @@ Verbatim /@ Catenate[First[rule]]]},
    Lookup[AssociationThread[created -> Range[Length[created]]], Key[#], 0] & /@ Catenate[Last[rule]]
  ]] /@ data["Rules"];
  hyperedges = foldedHyperedges[[unfolding["TokenFoldedTokens"]]];
  nextVertex = Max[0, Cases[Catenate[hyperedges[[First @ unfolding["EventOutputs"]]]], _Integer]];
  MapThread[
    Function[{foldedEvent, inputs, outputs, generation},
      Module[{eventInputs, eventOutputs, createdIndices, inputVertices, vertices},
        eventInputs = foldedHyperedges[[foldedInputs[[foldedEvent]]]];
        eventOutputs = foldedHyperedges[[foldedOutputs[[foldedEvent]]]];
        createdIndices = createdVertexIndices[[foldedRuleIndices[[foldedEvent]]]];
        (* folded vertex -> {vertex of this instance, ...} *)
        inputVertices = Merge[
          MapThread[Rule, {Catenate[eventInputs], Catenate[hyperedges[[inputs]]]}], DeleteDuplicates];
        vertices = If[Length[createdIndices] === Length[Catenate[eventOutputs]],
          MapThread[
            If[#2 === 0, Lookup[inputVertices, Key[#1], {}], {nextVertex + #2}] &,
            {Catenate[eventOutputs], createdIndices}]
        ,
          {{}}
        ];
        If[!AllTrue[vertices, Length[#] === 1 &],
          throw[Failure[
            "inconsistentUnfoldedEvent",
            <|"generation" -> generation,
              "outputs" -> eventOutputs,
              "rule" -> data["Rules"][[foldedRuleIndices[[foldedEvent]]]],
              "inputs" -> eventInputs|>]]
        ];
        nextVertex += Max[createdIndices, 0];
        hyperedges[[outputs]] = TakeList[First /@ vertices, Length /@ eventOutputs];
      ]],
    Rest /@ {
      unfolding["EventFoldedEvents"],
      unfolding["EventInputs"],
      unfolding["EventOutputs"],
      unfolding["EventGenerations"]}];
  hyperedges
];

(* Unfolds the tokens and events and evaluates the rules again to get the hyperedges, which is what the
   multihistory is if it is generated without deduplication. It does not use the hyperedges of the tokens after the
   initial state, so the hyperedges of a deduplication can be compared with it. *)

declareMessage[
  General::unmatchedUnfoldedEvent,
  "The unfolding in `expr` has an event of generation `generation` in which hyperedges `inputs` do not match the " <>
  "inputs of the rule `rule`, so the deduplication is not valid."];

hypergraphUnfolding[data_, maxGeneration_] := ModuleScope[
  rules = data["Rules"];
  unfolding = hypergraphUnfoldingLists[data, maxGeneration];
  ruleIndices = Normal[data["EventRuleIndices"]][[unfolding["EventFoldedEvents"]]];
  expressions = Normal[data["Expressions"]][[unfolding["TokenFoldedTokens"]]];
  nextVertex = Max[0, Cases[Catenate[expressions[[First @ unfolding["EventOutputs"]]]], _Integer]];
  MapThread[
    Function[{ruleIndex, inputs, outputs, generation}, Module[{ruleInputs, ruleOutputs, vertices, createdVertices},
      {ruleInputs, ruleOutputs} = List @@ rules[[ruleIndex]];
      vertices = If[Length /@ ruleInputs === Length /@ expressions[[inputs]],
        Merge[Thread[Catenate[ruleInputs] -> Catenate[expressions[[inputs]]]], DeleteDuplicates]
      ,
        <|None -> {}|>
      ];
      If[!AllTrue[vertices, Length[#] === 1 &],
        throw[Failure[
          "unmatchedUnfoldedEvent",
          <|"generation" -> generation, "inputs" -> expressions[[inputs]], "rule" -> rules[[ruleIndex]]|>]]
      ];
      createdVertices = DeleteDuplicates @ Select[Catenate[ruleOutputs], !KeyExistsQ[vertices, #] &];
      vertices = Join[
        First /@ vertices, AssociationThread[createdVertices -> nextVertex + Range[Length[createdVertices]]]];
      nextVertex += Length[createdVertices];
      expressions[[outputs]] = Map[vertices, ruleOutputs, {2}];
    ]],
    Rest /@ {ruleIndices, unfolding["EventInputs"], unfolding["EventOutputs"], unfolding["EventGenerations"]}];
  Append[unfolding, "Expressions" -> expressions]
];

(* DeduplicateTokens *)

declareRawProperty[
  deduplicateHypergraphTokens, SetReplaceType[HypergraphSubstitutionSystem, 0], DeduplicateTokens];

declareMessage[
  General::differentHyperedgeLengths,
  "Hyperedges `hyperedges` in `expr` have different lengths, so they cannot be deduplicated."];

declareMessage[
  General::mergedInitialVertices,
  "The deduplication in `expr` is not valid, because it merges different vertices of the initial state."];

declareMessage[
  General::notValidForAllGenerations,
  "The deduplication in `expr` is valid up to generation `generation`, but not for all generations, because " <>
  "`reason`. \"AllGenerations\" -> False allows such deduplications."];

declareMessage[
  General::notCheckedForAllGenerations,
  "The deduplication in `expr` is valid up to generation `generation`, but it cannot be checked for all " <>
  "generations, because `reason`. \"AllGenerations\" -> False allows such deduplications."];

Options[deduplicateHypergraphTokens] = Options[DeduplicateTokens];

(* Options are only given as rules, because {} is a list of tokens. *)

deduplicateHypergraphTokens[
    rawTokens : Except[_Rule | _RuleDelayed] ..., opts : (_Rule | _RuleDelayed) ...][Multihistory[_, data_]] :=
  ModuleScope[
    checkIfKnownOptions[deduplicateHypergraphTokens, {opts}];
    allGenerationsQ = allGenerationsOption[deduplicateHypergraphTokens, {opts}];
    result = foldedHypergraphHistory[data, rawTokens];
    (* The unfolding is checked for the initial state of the result, so that state should not change. *)
    If[!SameQ @@ (initialVertexCount /@ {data, Last[result]}), throw[Failure["mergedInitialVertices", <||>]]];
    checkHypergraphHistory[Last[result]];
    If[allGenerationsQ, checkAllGenerations[Last[result]]];
    result
  ];

(* data is a multihistory with deduplicated tokens that is valid up to its generation. Without some of the events up
   to that generation, it is not known which events of the later generations the deduplication merges. *)

checkAllGenerations[data_] := With[{
    check = If[data["TerminationReason"] =!= "Complete" || data["MaxDestroyerEvents"] =!= Infinity,
      <|"Valid" -> Indeterminate, "Reason" -> "the multihistory is generated with MaxEvents or MaxDestroyerEvents"|>
    ,
      deduplicationAllGenerationsCheck[data, $deduplicationMaxStateCount]
    ]},
  If[check["Valid"] =!= True,
    throw[Failure[
      If[check["Valid"] === False, "notValidForAllGenerations", "notCheckedForAllGenerations"],
      <|"generation" -> data["MaxGeneration"], "reason" -> check["Reason"]|>]]
  ]
];

(* Merges the tokens and the vertices at the same positions of their hyperedges without checking the result. *)

foldedHypergraphHistory[data_, rawTokens___] := ModuleScope[
  merged = mergedHistoryLists[data, rawTokens];
  expressions = Normal @ data["Expressions"];
  mergedTokens = Select[Range[Length[expressions]], merged["TokenRepresentatives"][[#]] =!= # &];
  mergedExpressions =
    Transpose[{expressions[[mergedTokens]], expressions[[merged["TokenRepresentatives"][[mergedTokens]]]]}];
  Scan[
    If[!SameQ @@ (Length /@ #), throw[Failure["differentHyperedgeLengths", <|"hyperedges" -> #|>]]] &,
    mergedExpressions];
  (* Vertices at the same positions of merged hyperedges are merged into the vertex that appears first. *)
  vertexOrder = First /@ PositionIndex[Catenate[expressions]];
  vertexRepresentatives = Dispatch @ Catenate[
    Thread[# -> First[MinimalBy[#, vertexOrder]]] & /@
      ConnectedComponents[Graph[UndirectedEdge @@@ Catenate[Transpose /@ mergedExpressions]]]];
  hypergraphHistory[
    data["Rules"],
    data["MaxGeneration"],
    data["MaxDestroyerEvents"],
    data["TerminationReason"],
    Replace[expressions[[merged["Tokens"]]], vertexRepresentatives, {2}],
    merged["EventRuleIndices"],
    merged["EventInputs"],
    merged["EventOutputs"],
    merged["EventGenerations"]]
];

initialVertexCount[data_] :=
  CountDistinct[Catenate[Normal[data["Expressions"]][[data["EventOutputs"]["Part", 1]]]]];

(* Checks that the unfolding is made by the rules up to "MaxGeneration" (hypergraphUnfolding throws otherwise), and
   that the hyperedges of the history are the hyperedges of every state of the unfolding with vertices renamed.
   Yields the unfolding. *)

declareMessage[
  General::inconsistentVertexNames,
  "The deduplication in `expr` is not valid, because the same vertex of the unfolding has multiple names `names`."];

declareMessage[
  General::coexistingMergedVertices,
  "The deduplication in `expr` is not valid, because it merges different vertices that exist at the same time. " <>
  "Hyperedges `hyperedge1` and `hyperedge2` of the unfolding become `foldedHyperedge1` and `foldedHyperedge2`."];

checkHypergraphHistory[data_] := ModuleScope[
  unfolding = hypergraphUnfolding[data, data["MaxGeneration"]];
  foldedExpressions = Normal[data["Expressions"]][[unfolding["TokenFoldedTokens"]]];
  (* {{vertex, foldedVertex, token}, ...} *)
  vertices = DeleteDuplicates @ Catenate @ MapThread[
    Thread[{#1, #2, #3}] &, {unfolding["Expressions"], foldedExpressions, Range[Length[foldedExpressions]]}];
  KeyValueMap[
    If[Length[#2] > 1, throw[Failure["inconsistentVertexNames", <|"names" -> #2|>]]] &,
    GroupBy[vertices, First -> (#[[2]] &), DeleteDuplicates]];
  throwCoexisting = Function[{token1, token2}, throw[Failure[
    "coexistingMergedVertices",
    <|"hyperedge1" -> unfolding["Expressions"][[token1]],
      "hyperedge2" -> unfolding["Expressions"][[token2]],
      "foldedHyperedge1" -> foldedExpressions[[token1]],
      "foldedHyperedge2" -> foldedExpressions[[token2]]|>]]];
  (* foldedVertex -> <|vertex -> {token, ...}, ...|> *)
  Scan[
    Function[{vertexTokens},
      Outer[
        Function[{token1, token2},
          If[token1 === token2 || unfolding["SpacelikeQ"][token1, token2], throwCoexisting[token1, token2]]],
        ##] & @@@ Subsets[Values[vertexTokens], {2}]],
    Select[GroupBy[vertices, {#[[2]] &, First -> Last}], Length[#] > 1 &]];
  unfolding
];
