Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["TokenDeduplicationGraph"]
PackageExport["MaximalTokenDeduplications"]

PackageScope["allGenerationsOption"]
PackageScope["tokenDeduplications"]
PackageScope["maximalTokenDeduplications"]
PackageScope["deduplicationAllGenerationsFailure"]

SetUsage @ "
TokenDeduplicationGraph[multihistory$] yields the graph of the token deduplications of multihistory$ that are valid \
for all generations.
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
* A deduplication is only kept if it is shown that it stays valid however far multihistory$ is continued. The \
generations after generation$ are used for that, so merges of tokens of different generations usually require \
generation$ to be smaller than the generation of multihistory$.
* With \"AllGenerations\" -> False, all deduplications that are valid up to the generation of multihistory$ are kept.
* MaxItems specifies the maximum number of deduplications that are valid up to the generation of multihistory$.
";

SetUsage @ "
MaximalTokenDeduplications[multihistory$] yields the token deduplications of multihistory$ that are valid for all \
generations and to which no merges can be added.
MaximalTokenDeduplications[multihistory$, generation$] only merges tokens up to generation$ directly.
* Deduplications are specified as lists of merged tokens, the same way as the vertices of TokenDeduplicationGraph, and \
are sorted starting from the one that leaves the fewest tokens.
* The deduplications that are not maximal are not enumerated, so larger multihistories can be used than in \
TokenDeduplicationGraph.
* With \"AllGenerations\" -> False, the maximal deduplications that are valid up to the generation of multihistory$ \
are returned.
* MaxItems specifies the maximum number of steps of the search.
";

declareMessage[
  General::invalidAllGenerations, "The value `value` of \"AllGenerations\" in `expr` should be True or False."];

allGenerationsOption[function_, opts_] := With[{value = OptionValue[function, opts, "AllGenerations"]},
  If[!BooleanQ[value], throw[Failure["invalidAllGenerations", <|"value" -> value|>]]];
  value
];

Options[MaximalTokenDeduplications] = Options[maximalTokenDeduplicationsProperty] =
  {"AllGenerations" -> True, MaxItems -> 10000};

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
    data,
    generation,
    OptionValue[maximalTokenDeduplicationsProperty, {opts}, MaxItems],
    False,
    allGenerationsOption[maximalTokenDeduplicationsProperty, {opts}]]["MergedTokens"]
);

declareMessage[MaximalTokenDeduplications::unexpectedArguments,
               "Only Multihistory, an optional generation and options are expected as MaximalTokenDeduplications " <>
               "arguments in `expr`."];
maximalTokenDeduplicationsProperty[___][_] := throw[Failure["unexpectedArguments", <||>]];

Options[TokenDeduplicationGraph] = Options[tokenDeduplicationGraph] =
  Normal @ Merge[{Options[Graph], {"AllGenerations" -> True, MaxItems -> 10000}}, Last];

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
    deduplications = tokenDeduplications[
      data,
      generation,
      OptionValue[tokenDeduplicationGraph, {opts}, MaxItems],
      allGenerationsOption[tokenDeduplicationGraph, {opts}]];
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

(* The number of states allGenerationsCheck can use for one deduplication. *)
$deduplicationMaxStateCount = 1000;

(* The number of deduplications for which closingQ can use allGenerationsCheck. Deduplications that leave fewer tokens
   are tried first, with which 10 were enough for all deduplications of the small systems this was tried on. *)
$closingMaxStepCount = 20;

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

  (* A deduplication that is valid up to the generation of the multihistory is shown to be valid for all generations
     in one of three ways. The first one, stableQ, only looks at the tokens and events that the multihistory has,
     and uses the following.

     1. Two vertices that are both created in the multihistory exist at the same time in one of its states, if they
        ever do. If one is created after the other, the other one is either still there right after that event, or
        is deleted forever. So merges of such vertices do not need the later generations.
     2. Vertices created later are only merged if they are created by merged events at the same place of the rule.
        Two events are merged if they have the same rule and merged inputs. If such events are always from branches
        that cannot happen together (are in conflict), these vertices never exist at the same time.
     3. Two merged events are in conflict if a pair of their inputs is, or if they share an input. So events that are
        not in conflict need all pairs of their inputs to be different merged tokens that are not in conflict.

     Therefore, it is enough that:
     a. the tokens of the last generation are not merged with inputs of the events up to maxGeneration. A set of
        merged tokens that has tokens up to maxGeneration only gets other tokens as outputs of events merged with
        these events. The first such event after the multihistory would use a token of the last generation, so there
        are none, and these sets do not change if the multihistory is continued;
     b. merged tokens that are not in conflict (as in a loop) are from before the last generation, so that the events
        that only use such tokens are in the multihistory;
     c. merged events of the multihistory are in conflict.
     Then, all other sets of merged tokens are outputs of merged events, which are in conflict by induction. *)

  historyGeneration = data["MaxGeneration"];
  conflictMatrix = With[{
      tokenPairMatrix = Function[{pairs}, Normal @ SparseArray[Thread[pairs -> 1], {tokenCount, tokenCount}]]},
    With[{causalMatrix = tokenPairMatrix[Select[Tuples[Range[tokenCount], 2], unfolding["CausalQ"] @@ # &]]},
      1 - IdentityMatrix[tokenCount] - tokenPairMatrix[Join[spacelikeTokens, Reverse /@ spacelikeTokens]] -
        causalMatrix - Transpose[causalMatrix]
    ]
  ];
  conflictQ = Function[{tokens}, conflictMatrix[[tokens[[1]], tokens[[2]]]] === 1];
  lastGenerationTokens = Select[Range[tokenCount], tokenGenerations[[#]] >= historyGeneration &];
  eventInputs = Function[{generation},
    Union @@ inputs[[Select[Range[Length[ruleIndices]], generations[[#]] <= generation &]]]];
  directlyMergedEventInputs = eventInputs[maxGeneration];
  (* Events are in conflict if and only if their outputs are. *)
  eventsWithOutputs = Select[Range[Length[ruleIndices]], outputs[[#]] =!= {} &];

  (* a. and b. for the events up to some generation, the inputs of which are usedTokens. *)
  lastGenerationCheckedQ = Function[{representatives, usedTokens},
    !IntersectingQ[representatives[[lastGenerationTokens]], representatives[[usedTokens]]] &&
      AllTrue[
        Catenate[Subsets[#, {2}] & /@ Select[GatherBy[Range[tokenCount], representatives[[#]] &], Length[#] > 1 &]],
        conflictQ[#] || Max[tokenGenerations[[#]]] < historyGeneration &]
  ];
  (* c. *)
  conflictingMergedEventsQ = Function[{representatives},
    AllTrue[
      Select[GatherBy[eventsWithOutputs, {ruleIndices[[#]], representatives[[inputs[[#]]]]} &], Length[#] > 1 &],
      Function[{events}, AllTrue[Subsets[outputs[[events, 1]], {2}], conflictQ]]]
  ];
  stableQ = Function[{representatives},
    lastGenerationCheckedQ[representatives, directlyMergedEventInputs] && conflictingMergedEventsQ[representatives]];

  (* The smallest generation such that the deduplication follows from the merges of the tokens up to it, which is the
     least restrictive one in a. *)
  mergeGeneration = Function[{representatives},
    SelectFirst[
      Union[tokenGenerations],
      Function[{generation},
        merge[
          Range[tokenCount],
          Catenate[
            Partition[#, 2, 1] & /@ GatherBy[
              Select[Range[tokenCount], tokenGenerations[[#]] <= generation &],
              Function[{token}, representatives[[token]]]]]] === representatives],
      Infinity]
  ];

  (* The other two ways:
     1. no matches are left in the multihistory, so it is the same for all generations;
     2. the folded multihistory has no matches left, see allGenerationsCheck. *)
  completeQ = Max[tokenGenerations] < historyGeneration;
  foldedCheck = Function[{representatives},
    allGenerationsCheck[
      Last @ foldedHypergraphHistory[
        data, Select[GatherBy[Range[tokenCount], Function[{token}, representatives[[token]]]], Length[#] > 1 &]],
      $deduplicationMaxStateCount]];
  closedQ = Function[{representatives}, foldedCheck[representatives]["Valid"] === True];

  (* A deduplication is also valid for all generations if one that merges more is, because merging less keeps
     different vertices different. If hyperedges of the folded multihistory match a rule, and it has no such event,
     a deduplication that merges more can only have no matches left if it merges these hyperedges with the inputs of
     an event of the multihistory with that rule. So, such events are tried one by one until no matches are left. *)
  closingQ = Function[{initialRepresentatives},
    Module[{
        stack = {initialRepresentatives}, triedQ = <|initialRepresentatives -> True|>, stepCount = 0, foundQ = False,
        representatives, check, matchedTokens},
      While[stack =!= {} && !foundQ && stepCount < $closingMaxStepCount,
        ++stepCount;
        {representatives, stack} = {First[stack], Rest[stack]};
        check = foldedCheck[representatives];
        Which[
          check["Valid"] === True,
            foundQ = True,
          KeyExistsQ[check, "MissingMatch"],
            (* Tokens of the folded multihistory are the tokens that the others are merged into. *)
            matchedTokens = Union[representatives][[check["MissingMatch"][[2]]]];
            (* The deduplications that leave fewer tokens are tried first, because they are closer to having no
               matches left. *)
            stack = Join[
              SortBy[
                Select[
                  DeleteDuplicates[
                    merge[representatives, Transpose[{matchedTokens, inputs[[#]]}]] & /@ Select[
                      Range[Length[ruleIndices]],
                      ruleIndices[[#]] === check["MissingMatch"][[1]] &&
                        Length[inputs[[#]]] === Length[matchedTokens] &]],
                  !KeyExistsQ[triedQ, #] && (triedQ[#] = True; validQ[#]) &],
                CountDistinct],
              stack];
        ];
      ];
      foundQ
    ]
  ];

  <|"TokenCount" -> tokenCount,
    "DirectlyMergedTokens" -> directlyMergedTokens,
    "Merge" -> merge,
    "ValidQ" -> validQ,
    "StableQ" -> stableQ,
    (* Only for the deduplications that are valid up to the generation of the multihistory. Deduplications that merge
       less than the ones for which this is True are valid for all generations as well. *)
    "AllGenerationsQ" -> Function[{representatives}, completeQ || stableQ[representatives] || closedQ[representatives]],
    (* The same for a deduplication that is not made from the merges of the tokens up to maxGeneration, and without
       closedQ. Yields None if it is shown to be valid for all generations, and the reason for messages otherwise. *)
    "AllGenerationsFailure" -> Function[{representatives},
      Which[
        completeQ ||
            conflictingMergedEventsQ[representatives] &&
              lastGenerationCheckedQ[representatives, eventInputs[mergeGeneration[representatives]]] ||
            closingQ[representatives],
          None,
        (* Later generations do not change which events of the multihistory are merged. *)
        !conflictingMergedEventsQ[representatives],
          "it merges events that can happen in the same history, and merging more tokens does not yield a " <>
            "multihistory for which AllGenerationsQ is True",
        True,
          "it merges tokens of generation " <> ToString[historyGeneration] <>
            ", and the events that use them, which are needed to check it, are not in the multihistory"
      ]]|>
];

(* Every pair of tokens that is merged in a valid deduplication is valid on its own, because merging less keeps
   different vertices different. *)

validDeduplicationPairs[functions_] := Select[
  Subsets[functions["DirectlyMergedTokens"], {2}],
  functions["ValidQ"][functions["Merge"][Range[functions["TokenCount"]], {#}]] &];

(* data is a complete unfolded multihistory, and tokens with the same representatives are merged. *)

deduplicationAllGenerationsFailure[data_, representatives_] :=
  deduplicationFunctions[data, Infinity]["AllGenerationsFailure"][representatives];

deduplicationLists[functions_, deduplications_] := <|
  "Representatives" -> deduplications,
  (* The tokens after maxGeneration are not listed, because their merges follow from the merges of the others. *)
  "MergedTokens" -> (
    Sort @ Select[GatherBy[functions["DirectlyMergedTokens"], Function[{token}, #[[token]]]], Length[#] > 1 &] & /@
      deduplications),
  "TokenCounts" -> CountDistinct /@ deduplications|>;

(* Finds all deduplications that are valid up to the generation of the multihistory, and only keeps the ones shown to
   be valid for all generations if allGenerationsQ is True. "Edges" are pairs of their indices, the second of which is
   made from the first one by merging a pair of tokens. *)

tokenDeduplications[data_, maxGeneration_, maxCount_, allGenerationsQ_ : False] := ModuleScope[
  functions = deduplicationFunctions[data, maxGeneration];
  {tokenCount, merge, validQ} = functions /@ {"TokenCount", "Merge", "ValidQ"};
  validPairs = validDeduplicationPairs[functions];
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
  deduplications = Keys[deduplicationIndices];
  edges = DeleteDuplicates @ Normal @ edges;

  If[allGenerationsQ,
    (* A deduplication is valid for all generations if one that merges more is. All such deduplications are reachable
       by edges, and are checked first because they have fewer tokens. *)
    Module[{
        nextDeduplications = GroupBy[edges, First -> Last],
        shownQ = ConstantArray[False, Length[deduplications]],
        newIndices},
      Scan[
        Function[{index},
          shownQ[[index]] = AnyTrue[Lookup[nextDeduplications, index, {}], shownQ[[#]] &] ||
            functions["AllGenerationsQ"][deduplications[[index]]]],
        Ordering[CountDistinct /@ deduplications]];
      newIndices = AssociationThread[Pick[Range[Length[deduplications]], shownQ] -> Range[Count[shownQ, True]]];
      deduplications = Pick[deduplications, shownQ];
      edges = Map[newIndices, Select[edges, AllTrue[#, KeyExistsQ[newIndices, #] &] &], {2}];
    ]
  ];

  Append[deduplicationLists[functions, deduplications], "Edges" -> edges]
];

(* Finds the valid deduplications to which no valid pair can be added, starting from the one with the fewest tokens.
   If onlyFewestTokensQ is True, only the deduplications that leave the fewest tokens up to maxGeneration are found.

   If allGenerationsQ is True, only the deduplications that are shown to be valid for all generations are found. These
   are the maximal deduplications for which stableQ is True, and the maximal deduplications up to the generation of
   the multihistory for which closedQ is True. Deduplications for which closedQ is True that are not maximal up to
   the generation of the multihistory are not searched for, so a maximal deduplication can be missed if a
   deduplication that merges more is valid up to the generation of the multihistory, but not later. *)

maximalTokenDeduplications[
    data_, maxGeneration_, maxStepCount_, onlyFewestTokensQ_, allGenerationsQ_ : False] := ModuleScope[
  functions = deduplicationFunctions[data, maxGeneration];
  {tokenCount, directlyMergedTokens, merge, validQ, stableQ} =
    functions /@ {"TokenCount", "DirectlyMergedTokens", "Merge", "ValidQ", "StableQ"};
  validPairs = validDeduplicationPairs[functions];
  directTokenCount = Function[{representatives}, CountDistinct[representatives[[directlyMergedTokens]]]];
  search = maximalDeduplicationSearch[functions, maxStepCount, onlyFewestTokensQ];
  maximalDeduplications = search[validQ, validPairs];
  If[allGenerationsQ && !AllTrue[maximalDeduplications, functions["AllGenerationsQ"]],
    Module[{
        candidates,
        stableValidQ = Function[{representatives}, validQ[representatives] && stableQ[representatives]]},
      (* Merging less than a deduplication for which stableQ is True keeps it True, which is what the search needs. *)
      candidates = Union[
        Select[maximalDeduplications, functions["AllGenerationsQ"]],
        search[stableValidQ, Select[validPairs, stableQ[merge[Range[tokenCount], {#}]] &]]];
      (* candidate2[[candidate1]] === candidate2 if the second deduplication merges everything the first one does. *)
      maximalDeduplications = Select[
        candidates,
        Function[{candidate1},
          NoneTrue[
            candidates,
            Function[{candidate2}, candidate1 =!= candidate2 && candidate2[[candidate1]] === candidate2]]]];
      If[onlyFewestTokensQ, maximalDeduplications = MinimalBy[maximalDeduplications, directTokenCount]];
    ]
  ];
  deduplicationLists[functions, SortBy[maximalDeduplications, {directTokenCount, CountDistinct, # &}]]
];

(* Finds the maximal deduplications for which predicateQ is True. If merging all pairs that can be merged is allowed,
   that is the only maximal deduplication. Otherwise, the pairs are added one by one, and the search continues
   separately with and without the pair that makes the deduplication not allowed. Deduplications found without a pair
   may be not maximal, so they are checked at the end. *)

maximalDeduplicationSearch[functions_, maxStepCount_, onlyFewestTokensQ_][predicateQ_, allowedPairs_] := ModuleScope[
  {tokenCount, directlyMergedTokens, merge} = functions /@ {"TokenCount", "DirectlyMergedTokens", "Merge"};
  allowedQ = Function[{representatives, forbiddenPairs},
    NoneTrue[forbiddenPairs, SameQ @@ representatives[[#]] &] && predicateQ[representatives]];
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
        (* No allowed deduplication of this branch has fewer tokens than all pairs merged. *)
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
  search[Range[tokenCount], allowedPairs, {}];
  Select[
    Keys[found],
    Function[{representatives},
      (!onlyFewestTokensQ || directTokenCount[representatives] === fewestTokenCount) &&
        NoneTrue[allowedPairs, !SameQ @@ representatives[[#]] && predicateQ[merge[representatives, {#}]] &]]]
];
