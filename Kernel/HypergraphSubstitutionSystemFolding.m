Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["hypergraphUnfolding"]
PackageScope["foldedHypergraphHistory"]

(* Unfold *)

declareRawProperty[unfoldHypergraph, SetReplaceType[HypergraphSubstitutionSystem, 0], Unfold];

unfoldHypergraph[][object : Multihistory[_, data_]] := unfoldHypergraph[data["MaxGeneration"]][object];

declareMessage[
  General::notGeneratedGeneration,
  "The multihistory in `expr` cannot be unfolded up to generation `generation`. It only describes the evolution up " <>
  "to generation `multihistoryGeneration`, because `reason`."];

declareMessage[
  General::infiniteUnfolding,
  "The unfolding of the multihistory in `expr` is infinite, so the generation should be specified."];

(* The number of states allGenerationsCheck can use. *)
$unfoldMaxStateCount = 10000;

unfoldHypergraph[maxGeneration_][Multihistory[_, data_]] := ModuleScope[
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
  unfoldedHypergraphHistory[data, hypergraphUnfolding[data, maxGeneration], maxGeneration]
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

(* Unfolds the tokens and events and evaluates the rules again to get the hyperedges, because vertices that have the
   same name in a folded history are different vertices in different instances of their creator events. *)

declareMessage[
  General::unmatchedUnfoldedEvent,
  "The unfolding in `expr` has an event of generation `generation` in which hyperedges `inputs` do not match the " <>
  "inputs of the rule `rule`, so the deduplication is not valid."];

hypergraphUnfolding[data_, maxGeneration_] := ModuleScope[
  rules = data["Rules"];
  maxInputCount = Max[Length /@ rules[[All, 1]], 0];
  (* The same order as libSetReplace uses in generateHypergraphSubstitutionSystem: lists of tokens are compared by
     elements first, and by lengths if one starts with the other. *)
  unfolding = unfoldingLists[
    data, maxGeneration, {PadRight[Sort[#1], maxInputCount], PadRight[#1, maxInputCount], #2} &];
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
  General::notShownForAllGenerations,
  "The deduplication in `expr` is valid up to generation `generation`, but it is not shown to be valid for all " <>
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
    unfolding = checkHypergraphHistory[Last[result]];
    If[allGenerationsQ,
      Replace[allGenerationsFailure[Last[result], unfolding], reason : Except[None] :> throw[Failure[
        "notShownForAllGenerations", <|"generation" -> Last[result]["MaxGeneration"], "reason" -> reason|>]]]
    ];
    result
  ];

(* data is a multihistory with deduplicated tokens that is valid up to its generation, and unfolding is its unfolding
   up to that generation. The deduplication is valid for all generations if no matches are left in data, see
   allGenerationsCheck. Otherwise, the tokens and events of the unfolding should be enough to show that it is, see
   deduplicationFunctions. Yields None if it is shown to be valid, and the reason for messages otherwise. *)

allGenerationsFailure[data_, unfolding_] := Which[
  allGenerationsCheck[data, $unfoldMaxStateCount]["Valid"] === True,
    None,
  data["TerminationReason"] =!= "Complete" || data["MaxDestroyerEvents"] =!= Infinity,
    "the multihistory is generated with MaxEvents or MaxDestroyerEvents",
  True,
    deduplicationAllGenerationsFailure[
      Last @ unfoldedHypergraphHistory[data, unfolding, data["MaxGeneration"]],
      (* Tokens are merged into the first tokens of the unfolding that are folded to the same token. *)
      Lookup[First /@ PositionIndex[unfolding["TokenFoldedTokens"]], unfolding["TokenFoldedTokens"]]]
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
