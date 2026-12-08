Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["TokenDeduplicationGraph"]
PackageExport["MaximalTokenDeduplications"]

PackageScope["tokenDeduplications"]
PackageScope["maximalTokenDeduplications"]

SetUsage @ "
TokenDeduplicationGraph[multihistory$] yields the graph of all valid token deduplications of multihistory$.
TokenDeduplicationGraph[multihistory$, generation$] only merges tokens up to generation$ directly. Later tokens are \
only merged if that follows from the earlier merges.
* Vertices are deduplications specified as lists of merged tokens {{token$1, token$2, $$}, $$}, which can be used in \
DeduplicateTokens. The vertex {} is multihistory$ itself.
* If generation$ is specified, only the tokens up to generation$ are listed in the vertices.
* There is an edge from a deduplication to another one if the second one merges everything the first one does, and \
there are no deduplications between them. Every edge corresponds to merging a single pair of tokens.
* Vertices with no outgoing edges are the maximal deduplications.
* VertexWeight of the vertices is the number of tokens left after the deduplication.
* A deduplication is valid if different vertices that exist at the same time stay different.
* multihistory$ should be a complete unfolded multihistory of HypergraphSubstitutionSystem.
* MaxItems specifies the maximum number of deduplications.
";

SetUsage @ "
MaximalTokenDeduplications[multihistory$] yields the valid token deduplications of multihistory$ to which no merges \
can be added.
MaximalTokenDeduplications[multihistory$, generation$] only merges tokens up to generation$ directly.
* Deduplications are specified as lists of merged tokens, the same way as the vertices of TokenDeduplicationGraph, and \
are sorted starting from the one that leaves the fewest tokens.
* The deduplications that are not maximal are not enumerated, so larger multihistories can be used than in \
TokenDeduplicationGraph.
* MaxItems specifies the maximum number of steps of the search.
";

Options[MaximalTokenDeduplications] = Options[maximalTokenDeduplicationsProperty] = {MaxItems -> 10000};

SyntaxInformation[MaximalTokenDeduplications] = {
  "ArgumentsPattern" -> {multihistoryOrGeneration_., generation_., OptionsPattern[]},
  "OptionNames" -> Options[MaximalTokenDeduplications][[All, 1]]};

declareRawProperty[
  maximalTokenDeduplicationsProperty,
  SetReplaceType[HypergraphSubstitutionSystem, 0],
  MaximalTokenDeduplications];

maximalTokenDeduplicationsProperty[opts : OptionsPattern[]][object_] :=
  maximalTokenDeduplicationsProperty[Infinity, opts][object];

maximalTokenDeduplicationsProperty[
    generation : Except[_ ? OptionQ], opts : OptionsPattern[]][Multihistory[_, data_]] := (
  checkIfKnownOptions[maximalTokenDeduplicationsProperty, {opts}];
  checkGeneration[generation];
  maximalTokenDeduplications[
    data, generation, OptionValue[maximalTokenDeduplicationsProperty, {opts}, MaxItems], False]["MergedTokens"]
);

declareMessage[MaximalTokenDeduplications::unexpectedArguments,
               "Only Multihistory, an optional generation and options are expected as MaximalTokenDeduplications " <>
               "arguments in `expr`."];
maximalTokenDeduplicationsProperty[___][_] := throw[Failure["unexpectedArguments", <||>]];

Options[TokenDeduplicationGraph] = Options[tokenDeduplicationGraph] =
  Normal @ Merge[{Options[Graph], {MaxItems -> 10000}}, Last];

SyntaxInformation[TokenDeduplicationGraph] = {
  "ArgumentsPattern" -> {multihistoryOrGeneration_., generation_., OptionsPattern[]},
  "OptionNames" -> Options[TokenDeduplicationGraph][[All, 1]]};

declareRawProperty[
  tokenDeduplicationGraph, SetReplaceType[HypergraphSubstitutionSystem, 0], TokenDeduplicationGraph];

tokenDeduplicationGraph[opts : OptionsPattern[]][object_] := tokenDeduplicationGraph[Infinity, opts][object];

tokenDeduplicationGraph[generation : Except[_ ? OptionQ], opts : OptionsPattern[]][Multihistory[_, data_]] :=
  ModuleScope[
    checkIfKnownOptions[tokenDeduplicationGraph, {opts}];
    checkGeneration[generation];
    deduplications = tokenDeduplications[data, generation, OptionValue[tokenDeduplicationGraph, {opts}, MaxItems]];
    (* Merging a pair of tokens can add multiple merges at once, so some of the edges follow from the others. *)
    result = Graph[
      TransitiveReductionGraph @ Graph[
        deduplications["MergedTokens"],
        DirectedEdge @@@ Map[deduplications["MergedTokens"][[#]] &, deduplications["Edges"], {2}]],
      VertexWeight -> deduplications["TokenCounts"],
      FilterRules[{opts}, Options[Graph]],
      GraphLayout -> "LayeredDigraphEmbedding"];
    If[!GraphQ[result], throw[Failure[None, <||>]]];
    result
  ];

declareMessage[TokenDeduplicationGraph::unexpectedArguments,
               "Only Multihistory, an optional generation and options are expected as TokenDeduplicationGraph " <>
               "arguments in `expr`."];
tokenDeduplicationGraph[___][_] := throw[Failure["unexpectedArguments", <||>]];

declareMessage[
  General::incompleteMultihistory,
  "The multihistory in `expr` should have all events up to its generation, that is, it should be generated without " <>
  "MaxEvents and MaxDestroyerEvents."];

declareMessage[
  General::foldedMultihistory,
  "The multihistory in `expr` should not have deduplicated tokens, and should have the order of events that Unfold " <>
  "yields."];

declareMessage[General::tooManyDeduplications, "There are more than `count` deduplications in `expr`."];

declareMessage[
  General::tooManySearchSteps, "Maximal deduplications in `expr` are not found in `count` steps of the search."];

(* A deduplication is a list in which every token is mapped to the smallest token it is merged with. Only the tokens up
   to maxGeneration are merged directly.

   The multihistory has all events up to its generation, so the tokens that the rules can match together are exactly
   the inputs of its events. Merged tokens have the same contents up to names of the vertices, so the rules match
   merged tokens the same way as long as different vertices of tokens that can be matched together stay different. The
   unfolding then gets no new events, and the only thing left to check is that different vertices that exist at the
   same time are not merged. *)

deduplicationFunctions[data_, maxGeneration_] := ModuleScope[
  If[data["TerminationReason"] =!= "Complete" || data["MaxDestroyerEvents"] =!= Infinity,
    throw[Failure["incompleteMultihistory", <||>]]
  ];
  expressions = Normal @ data["Expressions"];
  tokenCount = Length[expressions];
  {ruleIndices, inputs, outputs, generations} =
    Rest @ Normal @ data[#] & /@ {"EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations"};
  (* hypergraphUnfolding also checks that the events are made by the rules. *)
  unfolding = hypergraphUnfolding[data, data["MaxGeneration"]];
  If[unfolding["TokenFoldedTokens"] =!= Range[tokenCount] ||
      unfolding["EventFoldedEvents"] =!= Range[Length[ruleIndices] + 1],
    throw[Failure["foldedMultihistory", <||>]]
  ];

  tokenGenerations = ConstantArray[0, tokenCount];
  MapThread[(tokenGenerations[[#1]] = #2) &, {outputs, generations}];
  directlyMergedTokens = Select[Range[tokenCount], tokenGenerations[[#]] <= maxGeneration &];

  (* Vertices are replaced with indices. coexistingVertices[[vertex1, vertex2]] is 1 if different vertices appear in
     the same state: either in the same token, or in spacelike-separated tokens. *)
  vertexIndices = First /@ PositionIndex[DeleteDuplicates @ Catenate[expressions]];
  tokenVertices = Map[vertexIndices, expressions, {2}];
  tokenLengths = Length /@ tokenVertices;
  spacelikeTokens = Select[Subsets[Range[tokenCount], {2}], unfolding["SpacelikeQ"] @@ # &];
  coexistingVertices = Normal @ SparseArray[
    DeleteDuplicates @ Catenate[{#, Reverse[#]} & /@ DeleteCases[
      Join[
        Catenate[Subsets[#, {2}] & /@ tokenVertices],
        Catenate[Tuples[{tokenVertices[[#1]], tokenVertices[[#2]]}] & @@@ spacelikeTokens]],
      {vertex_, vertex_}]] -> 1,
    {Length[vertexIndices], Length[vertexIndices]}];

  (* Events with the same rule and the same inputs are the same event, so their outputs are merged as well. *)
  merge = Function[{initialRepresentatives, initialTokensToMerge},
    Module[{representatives = initialRepresentatives, tokensToMerge = initialTokensToMerge},
      While[tokensToMerge =!= {},
        Scan[
          With[{mergedRepresentatives = Sort[representatives[[#]]]},
            representatives = Replace[representatives, Last[mergedRepresentatives] -> First[mergedRepresentatives], {1}]
          ] &,
          tokensToMerge];
        tokensToMerge = Select[
          Catenate[
            Catenate[Partition[#, 2, 1] & /@ Transpose[outputs[[#]]]] & /@ Select[
              GatherBy[Range[Length[ruleIndices]], {ruleIndices[[#]], representatives[[inputs[[#]]]]} &],
              Length[#] > 1 &]],
          !SameQ @@ representatives[[#]] &];
      ];
      representatives
    ]
  ];

  validQ = Function[{representatives},
    With[{mergedTokens = Select[Range[tokenCount], representatives[[#]] =!= # &]},
      tokenLengths[[mergedTokens]] === tokenLengths[[representatives[[mergedTokens]]]] &&
        AllTrue[
          ConnectedComponents @ Graph[
            UndirectedEdge @@@ Catenate[
              Transpose /@
                Transpose[{tokenVertices[[mergedTokens]], tokenVertices[[representatives[[mergedTokens]]]]}]]],
          Total[coexistingVertices[[#, #]], 2] === 0 &]
    ]
  ];

  <|"TokenCount" -> tokenCount,
    "DirectlyMergedTokens" -> directlyMergedTokens,
    "Merge" -> merge,
    "ValidQ" -> validQ,
    (* Every pair of tokens that is merged in a valid deduplication is valid on its own, because merging less keeps
       different vertices different. *)
    "ValidPairs" -> Select[Subsets[directlyMergedTokens, {2}], validQ[merge[Range[tokenCount], {#}]] &]|>
];

deduplicationLists[functions_, deduplications_] := <|
  "Representatives" -> deduplications,
  (* The tokens after maxGeneration are not listed, because their merges follow from the merges of the others. *)
  "MergedTokens" -> (
    Sort @ Select[GatherBy[functions["DirectlyMergedTokens"], Function[{token}, #[[token]]]], Length[#] > 1 &] & /@
      deduplications),
  "TokenCounts" -> CountDistinct /@ deduplications|>;

(* Finds all valid deduplications. "Edges" are pairs of their indices, the second of which is made from the first one
   by merging a pair of tokens. *)

tokenDeduplications[data_, maxGeneration_, maxCount_] := ModuleScope[
  functions = deduplicationFunctions[data, maxGeneration];
  {tokenCount, merge, validQ, validPairs} = functions /@ {"TokenCount", "Merge", "ValidQ", "ValidPairs"};
  deduplicationIndices = <|Range[tokenCount] -> 1|>;
  queue = CreateDataStructure["Queue", {Range[tokenCount]}];
  edges = CreateDataStructure["DynamicArray"];
  While[!queue["EmptyQ"],
    Module[{representatives = queue["Pop"], newRepresentatives},
      Scan[
        Function[{tokens},
          newRepresentatives = merge[representatives, {tokens}];
          If[validQ[newRepresentatives],
            If[!KeyExistsQ[deduplicationIndices, newRepresentatives],
              If[Length[deduplicationIndices] >= maxCount,
                throw[Failure["tooManyDeduplications", <|"count" -> maxCount|>]]
              ];
              deduplicationIndices[newRepresentatives] = Length[deduplicationIndices] + 1;
              queue["Push", newRepresentatives];
            ];
            edges["Append", {deduplicationIndices[representatives], deduplicationIndices[newRepresentatives]}];
          ];
        ],
        DeleteDuplicatesBy[
          Select[validPairs, !SameQ @@ representatives[[#]] &], Sort[representatives[[#]]] &]];
    ]
  ];

  Append[deduplicationLists[functions, Keys[deduplicationIndices]], "Edges" -> DeleteDuplicates @ Normal @ edges]
];

(* Finds the valid deduplications to which no valid pair can be added, starting from the one with the fewest tokens.
   If onlyFewestTokensQ is True, only the deduplications that leave the fewest tokens up to maxGeneration are found.

   If merging all pairs that can be merged is valid, that is the only maximal deduplication. Otherwise, the pairs are
   added one by one, and the search continues separately with and without the pair that makes the deduplication
   invalid. Deduplications found without a pair may be not maximal, so they are checked at the end. *)

maximalTokenDeduplications[data_, maxGeneration_, maxStepCount_, onlyFewestTokensQ_] := ModuleScope[
  functions = deduplicationFunctions[data, maxGeneration];
  {tokenCount, directlyMergedTokens, merge, validQ, validPairs} =
    functions /@ {"TokenCount", "DirectlyMergedTokens", "Merge", "ValidQ", "ValidPairs"};
  allowedQ = Function[{representatives, forbiddenPairs},
    NoneTrue[forbiddenPairs, SameQ @@ representatives[[#]] &] && validQ[representatives]];
  directTokenCount = Function[{representatives}, CountDistinct[representatives[[directlyMergedTokens]]]];
  found = <||>;
  fewestTokenCount = Infinity;
  stepCount = 0;
  search = Function[{representatives, pairs, forbiddenPairs},
    Module[{compatiblePairs, mergedRepresentatives, nextRepresentatives, breakingPair = None},
      If[++stepCount > maxStepCount, throw[Failure["tooManySearchSteps", <|"count" -> maxStepCount|>]]];
      compatiblePairs = Select[
        pairs, !SameQ @@ representatives[[#]] && allowedQ[merge[representatives, {#}], forbiddenPairs] &];
      mergedRepresentatives = merge[representatives, compatiblePairs];
      Which[
        (* No valid deduplication of this branch has fewer tokens than all pairs merged. *)
        onlyFewestTokensQ && directTokenCount[mergedRepresentatives] > fewestTokenCount,
          Null,
        allowedQ[mergedRepresentatives, forbiddenPairs],
          found[mergedRepresentatives] = True;
          fewestTokenCount = Min[fewestTokenCount, directTokenCount[mergedRepresentatives]],
        True,
          mergedRepresentatives = representatives;
          Scan[
            Function[{pair},
              nextRepresentatives = merge[mergedRepresentatives, {pair}];
              If[allowedQ[nextRepresentatives, forbiddenPairs],
                mergedRepresentatives = nextRepresentatives
              ,
                breakingPair = pair;
                Return[Null, Scan]
              ]
            ],
            compatiblePairs];
          search[merge[representatives, {breakingPair}], DeleteCases[compatiblePairs, breakingPair], forbiddenPairs];
          search[representatives, DeleteCases[compatiblePairs, breakingPair], Append[forbiddenPairs, breakingPair]]
      ];
    ]
  ];
  search[Range[tokenCount], validPairs, {}];
  maximalDeduplications = Select[
    Keys[found],
    Function[{representatives},
      (!onlyFewestTokensQ || directTokenCount[representatives] === fewestTokenCount) &&
        NoneTrue[validPairs, !SameQ @@ representatives[[#]] && validQ[merge[representatives, {#}]] &]]];
  deduplicationLists[functions, SortBy[maximalDeduplications, {directTokenCount, CountDistinct, # &}]]
];
