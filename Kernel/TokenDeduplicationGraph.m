Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["TokenDeduplicationGraph"]
PackageExport["MaximalTokenDeduplications"]

PackageScope["allGenerationsOption"]
PackageScope["tokenDeduplications"]
PackageScope["maximalTokenDeduplications"]
PackageScope["$deduplicationMaxStateCount"]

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
* A deduplication is only kept if it stays valid however far multihistory$ is continued, which is checked without \
generating more generations.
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
* With \"FewestTokens\" -> True, only the deduplications that leave the fewest tokens up to generation$ are returned. \
The other maximal deduplications are not enumerated either. There can be thousands of them in a multihistory with \
twenty tokens.
* With \"AllGenerations\" -> False, the maximal deduplications that are valid up to the generation of multihistory$ \
are returned.
* MaxItems specifies the maximum number of deduplications the search can try.
";

declareMessage[
  General::invalidAllGenerations, "The value `value` of \"AllGenerations\" in `expr` should be True or False."];

allGenerationsOption[function_, opts_] := With[{value = OptionValue[function, opts, "AllGenerations"]},
  If[!BooleanQ[value], throw[Failure["invalidAllGenerations", <|"value" -> value|>]]];
  value
];

declareMessage[
  General::invalidFewestTokens, "The value `value` of \"FewestTokens\" in `expr` should be True or False."];

Options[MaximalTokenDeduplications] = Options[maximalTokenDeduplicationsProperty] =
  {"AllGenerations" -> True, "FewestTokens" -> False, MaxItems -> 100000};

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
    With[{value = OptionValue[maximalTokenDeduplicationsProperty, {opts}, "FewestTokens"]},
      If[!BooleanQ[value], throw[Failure["invalidFewestTokens", <|"value" -> value|>]]];
      value
    ],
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
  General::tooManySearchSteps, "Maximal deduplications in `expr` are not found by trying `count` deduplications."];

declareMessage[
  General::notCheckedDeduplication,
  "The deduplication `deduplication` in `expr` is valid up to the generation of the multihistory, but it cannot be " <>
  "checked for all generations, because `reason`."];

(* A deduplication is a list in which every token is mapped to the smallest token it is merged with. Only the tokens up
   to maxGeneration are merged directly.

   The multihistory has all events up to its generation, so the tokens that the rules can match together are exactly
   the inputs of its events. Merged tokens have the same contents up to names of the vertices, so the rules match
   merged tokens the same way as long as different vertices of tokens that can be matched together stay different. The
   unfolding then gets no new events, and the only thing left to check is that different vertices that exist at the
   same time are not merged. *)

(* The number of markings and places deduplicationAllGenerationsCheck can use for one deduplication. A few hundred
   were enough for all deduplications of the small systems it was tried on. *)
$deduplicationMaxStateCount = 10000;

(* Merges pairs of tokens and everything that follows from that: events with the same rule and merged inputs are the
   same event, so their outputs are merged as well. Representatives are the smallest tokens of their classes.

   After two classes are merged, the events that use a token of one of them are only compared to the events that use a
   token of the other at the same position, because no other events can become the same. Events are padded with
   zeros, and the uses of a token as an input are listed in useEvents and usePositions after useOffsets of the token.

   Compiled functions are made when they are first used, so that loading the package does not wait for them. The
   length of the queue is counted here because Internal`BagLength does not compile. *)

mergeTokensCompiled := mergeTokensCompiled = Compile[{
    {initialRepresentatives, _Integer, 1}, {pairs, _Integer, 2},
    {eventRules, _Integer, 1}, {eventInputs, _Integer, 2}, {eventOutputs, _Integer, 2},
    {useOffsets, _Integer, 1}, {useEvents, _Integer, 1}, {usePositions, _Integer, 1}},
  Module[{
      representatives = initialRepresentatives, next = Range[Length[initialRepresentatives]],
      queue = Internal`Bag[Most[{0}]], queueLength = 0, queuePosition = 1, class1 = 0, class2 = 0, token1 = 0,
      token2 = 0, event1 = 0, event2 = 0, sameInputsQ = True, output1 = 0, output2 = 0, input = 0},
    (* Classes are circular lists, so that they can be listed and joined without searching for their tokens. *)
    Do[
      If[representatives[[token]] != token,
        next[[token]] = next[[representatives[[token]]]];
        next[[representatives[[token]]]] = token
      ],
      {token, Length[representatives]}];
    Do[
      Internal`StuffBag[queue, pairs[[index, 1]]];
      Internal`StuffBag[queue, pairs[[index, 2]]];
      queueLength += 2,
      {index, Length[pairs]}];
    While[queuePosition < queueLength,
      class1 = representatives[[Internal`BagPart[queue, queuePosition]]];
      class2 = representatives[[Internal`BagPart[queue, queuePosition + 1]]];
      queuePosition += 2;
      If[class1 != class2,
        If[class1 > class2, token1 = class1; class1 = class2; class2 = token1];
        token2 = class2;
        While[True,
          representatives[[token2]] = class1;
          token2 = next[[token2]];
          If[token2 == class2, Break[]]
        ];
        (* token1 goes over the tokens that were in class1, and token2 over the ones that were in class2. *)
        While[True,
          Do[
            event2 = useEvents[[use2]];
            token1 = class1;
            While[True,
              Do[
                event1 = useEvents[[use1]];
                If[event1 != event2 && usePositions[[use1]] == usePositions[[use2]] &&
                    eventRules[[event1]] == eventRules[[event2]],
                  sameInputsQ = True;
                  Do[
                    input = eventInputs[[event1, position]];
                    If[input == 0, Break[]];
                    If[representatives[[input]] != representatives[[eventInputs[[event2, position]]]],
                      sameInputsQ = False;
                      Break[]
                    ],
                    {position, Length[First[eventInputs]]}];
                  If[sameInputsQ,
                    Do[
                      output1 = eventOutputs[[event1, position]];
                      If[output1 == 0, Break[]];
                      output2 = eventOutputs[[event2, position]];
                      If[representatives[[output1]] != representatives[[output2]],
                        Internal`StuffBag[queue, output1];
                        Internal`StuffBag[queue, output2];
                        queueLength += 2
                      ],
                      {position, Length[First[eventOutputs]]}]
                  ]
                ],
                {use1, useOffsets[[token1]] + 1, useOffsets[[token1 + 1]]}];
              token1 = next[[token1]];
              If[token1 == class1, Break[]]
            ],
            {use2, useOffsets[[token2]] + 1, useOffsets[[token2 + 1]]}];
          token2 = next[[token2]];
          If[token2 == class2, Break[]]
        ];
        token1 = next[[class1]];
        next[[class1]] = next[[class2]];
        next[[class2]] = token1;
      ]
    ];
    representatives
  ]
];

(* Identifies the vertices at the same positions of merged tokens, and yields the smallest identified vertex for each
   vertex. Yields {} if merged tokens have different lengths, or, if checkQ is True, if identified vertices coexist,
   that is, if the deduplication is not valid. Tokens are padded with zeros. *)

identifyVerticesCompiled := identifyVerticesCompiled = Compile[{
    {representatives, _Integer, 1}, {tokenVertices, _Integer, 2}, {tokenLengths, _Integer, 1},
    {coexistingVertices, _Integer, 2}, {checkQ, True | False}},
  Module[{
      vertexRepresentatives = Range[Length[coexistingVertices]], identifiedVertices = Internal`Bag[Most[{0}]],
      identifiedCount = 0, validQ = True, representative = 0, vertex1 = 0, vertex2 = 0},
    Do[
      representative = representatives[[token]];
      If[representative != token,
        If[tokenLengths[[token]] != tokenLengths[[representative]], validQ = False; Break[]];
        Do[
          vertex1 = tokenVertices[[token, position]];
          vertex2 = tokenVertices[[representative, position]];
          While[vertexRepresentatives[[vertex1]] != vertex1, vertex1 = vertexRepresentatives[[vertex1]]];
          While[vertexRepresentatives[[vertex2]] != vertex2, vertex2 = vertexRepresentatives[[vertex2]]];
          If[vertex1 != vertex2,
            If[vertex1 > vertex2,
              vertexRepresentatives[[vertex1]] = vertex2,
              vertexRepresentatives[[vertex2]] = vertex1
            ];
            (* Every identified vertex is in one of these pairs, so only they need to be checked. *)
            Internal`StuffBag[identifiedVertices, tokenVertices[[token, position]]];
            Internal`StuffBag[identifiedVertices, tokenVertices[[representative, position]]];
            identifiedCount += 2
          ],
          {position, tokenLengths[[token]]}]
      ],
      {token, Length[representatives]}];
    If[validQ,
      Do[
        vertex1 = vertex;
        While[vertexRepresentatives[[vertex1]] != vertex1, vertex1 = vertexRepresentatives[[vertex1]]];
        vertexRepresentatives[[vertex]] = vertex1,
        {vertex, Length[vertexRepresentatives]}];
      If[checkQ,
        Do[
          vertex1 = Internal`BagPart[identifiedVertices, index1];
          Do[
            vertex2 = Internal`BagPart[identifiedVertices, index2];
            If[vertexRepresentatives[[vertex1]] == vertexRepresentatives[[vertex2]] &&
                coexistingVertices[[vertex1, vertex2]] == 1,
              validQ = False;
              Break[]
            ],
            {index2, index1 + 1, identifiedCount}];
          If[!validQ, Break[]],
          {index1, identifiedCount}]
      ]
    ];
    If[validQ, vertexRepresentatives, Most[{0}]]
  ]
];

(* Compiled functions need rectangular arrays that are not empty. *)
zeroPadded[lists_] := With[{length = Max[1, Length /@ lists]},
  Developer`ToPackedArray[PadRight[#, length] & /@ If[lists === {}, {{}}, lists]]];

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
  coexistingVertices = Developer`ToPackedArray @ Normal @ SparseArray[
    DeleteDuplicates @ Catenate[{#, Reverse[#]} & /@ DeleteCases[
      Join[
        Catenate[Subsets[#, {2}] & /@ tokenVertices],
        Catenate[Tuples[{tokenVertices[[#1]], tokenVertices[[#2]]}] & @@@ spacelikeTokens]],
      {vertex_, vertex_}]] -> 1,
    ConstantArray[Max[1, Length[vertexIndices]], 2]];

  tokenUses = Lookup[
    GroupBy[
      Catenate @ MapIndexed[
        Function[{tokens, event},
          MapIndexed[Function[{token, position}, token -> {event[[1]], position[[1]]}], tokens]],
        inputs],
      First -> Last],
    Range[tokenCount],
    {}];
  useOffsets = Developer`ToPackedArray @ Prepend[Accumulate[Length /@ tokenUses], 0];
  {useEvents, usePositions} = Developer`ToPackedArray @ Append[Catenate[tokenUses][[All, #]], 0] & /@ {1, 2};
  paddedRuleIndices = Developer`ToPackedArray @ Append[ruleIndices, 0];
  {paddedInputs, paddedOutputs, paddedTokenVertices} = zeroPadded /@ {inputs, outputs, tokenVertices};
  packedTokenLengths = Developer`ToPackedArray[tokenLengths];

  merge = Function[{representatives, tokensToMerge},
    If[tokensToMerge === {},
      representatives,
      mergeTokensCompiled[
        representatives,
        tokensToMerge,
        paddedRuleIndices,
        paddedInputs,
        paddedOutputs,
        useOffsets,
        useEvents,
        usePositions]
    ]
  ];

  (* Compiled functions do not take empty lists. *)
  identifyVertices = Function[{representatives, checkQ},
    If[representatives === {},
      {},
      identifyVerticesCompiled[representatives, paddedTokenVertices, packedTokenLengths, coexistingVertices, checkQ]
    ]
  ];

  validQ = Function[{representatives}, representatives === {} || identifyVertices[representatives, True] =!= {}];

  (* Whether a deduplication that is valid up to the generation of the multihistory is valid for all generations. If
     no matches are left in the multihistory, it is the multihistory for all generations. Otherwise, see
     deduplicationAllGenerationsCheck. Deduplications that merge less than a valid one are valid as well, because
     merging less keeps different vertices different. *)
  completeQ = Max[tokenGenerations] < data["MaxGeneration"];
  checkAllGenerations = Function[{representatives},
    Replace[
      deduplicationAllGenerationsCheck[
        Last @ foldedHypergraphHistory[
          data, Select[GatherBy[Range[tokenCount], Function[{token}, representatives[[token]]]], Length[#] > 1 &]],
        $deduplicationMaxStateCount],
      {KeyValuePattern["Valid" -> validity : True | False] :> validity,
       check_ :> throw[Failure[
         "notCheckedDeduplication",
         <|"deduplication" -> Select[
             GatherBy[directlyMergedTokens, Function[{token}, representatives[[token]]]], Length[#] > 1 &],
           "reason" -> check["Reason"]|>]]}]
  ];

  (* The check takes milliseconds, which is a thousand times longer than everything else that is done to a
     deduplication, so it is not repeated for the deduplications that merge less than one found valid, or more than
     one found not valid. For the latter to be the case more often, a deduplication that is not valid is replaced
     with a part of it that is still not valid, but from which no pair can be taken away. Such parts are usually
     small: a few pairs of tokens that cannot be merged together. *)
  validDeduplications = {};
  invalidDeduplications = {};
  knownAllGenerationsQ = Function[{representatives},
    Which[
      AnyTrue[validDeduplications, #[[representatives]] === # &], True,
      AnyTrue[invalidDeduplications, representatives[[#]] === representatives &], False,
      True, Missing[]
    ]
  ];
  smallestInvalidDeduplication = Function[{representatives},
    Module[{pairs, smallerDeduplication},
      pairs = Catenate[
        Thread[{First[#], Rest[#]}] & /@ GatherBy[directlyMergedTokens, Function[{token}, representatives[[token]]]]];
      Scan[
        Function[{pair},
          smallerDeduplication = merge[Range[tokenCount], DeleteCases[pairs, pair]];
          If[smallerDeduplication === representatives ||
              !Replace[
                knownAllGenerationsQ[smallerDeduplication],
                _Missing :> With[{validity = checkAllGenerations[smallerDeduplication]},
                  If[validity, AppendTo[validDeduplications, smallerDeduplication]];
                  validity
                ]],
            pairs = DeleteCases[pairs, pair]
          ]
        ],
        pairs];
      merge[Range[tokenCount], pairs]
    ]
  ];
  checkedDeduplications = <||>;
  allGenerationsQ = Function[{representatives},
    completeQ || Lookup[
      checkedDeduplications,
      Key[representatives],
      checkedDeduplications[representatives] = Replace[
        knownAllGenerationsQ[representatives],
        _Missing :> If[checkAllGenerations[representatives],
          AppendTo[validDeduplications, representatives];
          True
        ,
          AppendTo[invalidDeduplications, smallestInvalidDeduplication[representatives]];
          False
        ]]
    ]
  ];

  <|"TokenCount" -> tokenCount,
    "DirectlyMergedTokens" -> directlyMergedTokens,
    "TokenVertices" -> tokenVertices,
    "EventRuleIndices" -> ruleIndices,
    "EventInputs" -> inputs,
    "EventOutputs" -> outputs,
    "Merge" -> merge,
    "IdentifyVertices" -> identifyVertices,
    "ValidQ" -> validQ,
    "AllGenerationsQ" -> allGenerationsQ,
    "KnownInvalidQ" -> (knownAllGenerationsQ[#] === False &)|>
];

(* Every pair of tokens that is merged in a valid deduplication is valid on its own, because merging less keeps
   different vertices different. *)

validDeduplicationPairs[functions_] := Select[
  Subsets[functions["DirectlyMergedTokens"], {2}],
  functions["ValidQ"][functions["Merge"][Range[functions["TokenCount"]], {#}]] &];

deduplicationLists[functions_, deduplications_] := <|
  "Representatives" -> deduplications,
  (* The tokens after maxGeneration are not listed, because their merges follow from the merges of the others. *)
  "MergedTokens" -> (
    Sort @ Select[GatherBy[functions["DirectlyMergedTokens"], Function[{token}, #[[token]]]], Length[#] > 1 &] & /@
      deduplications),
  "TokenCounts" -> CountDistinct /@ deduplications|>;

(* Finds all deduplications that are valid up to the generation of the multihistory, and only keeps the ones that are
   valid for all generations if allGenerationsQ is True. "Edges" are pairs of their indices, the second of which is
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
    (* A deduplication is valid for all generations if one that merges more is, so it does not need to be checked.
       All such deduplications are reachable by edges, and are checked first because they have fewer tokens. *)
    Module[{
        nextDeduplications = GroupBy[edges, First -> Last],
        keptQ = ConstantArray[False, Length[deduplications]],
        newIndices},
      Scan[
        Function[{index},
          keptQ[[index]] = AnyTrue[Lookup[nextDeduplications, index, {}], keptQ[[#]] &] ||
            functions["AllGenerationsQ"][deduplications[[index]]]],
        Ordering[CountDistinct /@ deduplications]];
      newIndices = AssociationThread[Pick[Range[Length[deduplications]], keptQ] -> Range[Count[keptQ, True]]];
      deduplications = Pick[deduplications, keptQ];
      edges = Map[newIndices, Select[edges, AllTrue[#, KeyExistsQ[newIndices, #] &] &], {2}];
    ]
  ];

  Append[deduplicationLists[functions, deduplications], "Edges" -> edges]
];

(* Finds the valid deduplications to which no valid pair can be added, starting from the one with the fewest tokens.
   There can be thousands of them in a multihistory with twenty tokens, because the choices made in its different
   parts are multiplied. So, if fewestTokens is True, only the ones that leave the fewest tokens up to maxGeneration
   are found, which does not need the others to be listed. There can still be hundreds of them, so if fewestTokens
   is First, only one of them is found.

   If allGenerationsQ is True, the deduplications should be valid for all generations. Checking that is much slower
   than checking a deduplication up to the generation of the multihistory, and the search cannot be split into
   independent parts with it, because tokens that are merged in different parts can be used by the same event
   later. So searches that need fewer such checks are tried first. If all deduplications found by one of them are
   valid for all generations, no other deduplications that are valid for all generations are maximal. If only some
   of them are, no other ones have as few tokens. The searches are for the deduplications that
   1. are valid up to the generation of the multihistory, which are usually valid for all generations as well;
   2. also only merge pairs of tokens that can be merged for all generations on their own, which is skipped if only
      one deduplication is needed, because the other searches then check fewer deduplications than there are pairs;
   3. are valid for all generations. *)

maximalTokenDeduplications[
    data_, maxGeneration_, maxStepCount_, fewestTokens : True | False | First, allGenerationsQ_ : False] :=
      ModuleScope[
  functions = deduplicationFunctions[data, maxGeneration];
  {tokenCount, merge, validQ} = functions /@ {"TokenCount", "Merge", "ValidQ"};
  validPairs = validDeduplicationPairs[functions];
  directTokenCount =
    Function[{representatives}, CountDistinct[representatives[[functions["DirectlyMergedTokens"]]]]];
  search = deduplicationSearch[functions, maxStepCount, fewestTokens, ##] &;
  foundQ = Function[{deduplications},
    !allGenerationsQ || With[{allGenerationsDeduplications = Select[deduplications, functions["AllGenerationsQ"]]},
      If[Length[allGenerationsDeduplications] === Length[deduplications] ||
          (fewestTokens =!= False && allGenerationsDeduplications =!= {}),
        maximalDeduplications = allGenerationsDeduplications;
        True
      ,
        False
      ]
    ]
  ];
  allGenerationsPairs = validPairs;
  Which[
    foundQ[maximalDeduplications = search[validQ, True &, True, validPairs]],
      Null,
    fewestTokens =!= First && (
        {allGenerationsPairs, otherPairs} = Lookup[
          GroupBy[validPairs, functions["AllGenerationsQ"][merge[Range[tokenCount], {#}]] &], {True, False}, {}];
        foundQ[
          search[
            Function[{representatives},
              validQ[representatives] && NoneTrue[otherPairs, SameQ @@ representatives[[#]] &]],
            True &,
            True,
            allGenerationsPairs]]),
      Null,
    (* A deduplication that is tried is only checked for all generations if the search continues in it. Other
       deduplications that merge everything that makes it not valid are then not tried. *)
    fewestTokens =!= False,
      maximalDeduplications = search[
        Function[{representatives}, validQ[representatives] && !functions["KnownInvalidQ"][representatives]],
        functions["AllGenerationsQ"],
        False,
        allGenerationsPairs],
    True,
      maximalDeduplications = search[
        Function[{representatives}, validQ[representatives] && functions["AllGenerationsQ"][representatives]],
        True &,
        False,
        allGenerationsPairs]
  ];
  deduplicationLists[functions, SortBy[maximalDeduplications, {directTokenCount, CountDistinct, # &}]]
];

(* Searches for the deduplications made by merging allowedPairs of tokens for which predicateQ is True. It should
   stay True if less is merged. Yields the deduplications to which no pair can be added, or only the ones with the
   fewest tokens up to maxGeneration if fewestTokens is True, or only one of those if it is First.

   Unless fewestTokens is False, slowPredicateQ should be True for the deduplications as well. It is only used for
   the deduplications in which the search continues, and not for all the ones it tries.

   A search starts from a valid deduplication (the base), and candidates: pairs of tokens which can be merged in the
   base one at a time. Every deduplication with more merges than the base is made by merging some of them.

   1. If all candidates can be merged at once, that is the only maximal deduplication.
   2. If the candidates split into independent groups, the groups are searched separately. The maximal
      deduplications are then all combinations of the ones of the groups, and the fewest tokens are left by combining
      the ones that leave the fewest tokens in each group. This is only correct for some predicates, such as validity
      up to the generation of the multihistory, hence independentQ.
   3. Otherwise, see fewestSearch and maximalSearch below. *)

deduplicationSearch[
    functions_, maxStepCount_, fewestTokens_, predicateQ_, slowPredicateQ_, independentQ_, allowedPairs_] :=
      ModuleScope[
  {tokenCount, directlyMergedTokens, tokenVertices, eventRuleIndices, eventInputs, eventOutputs, merge,
      identifyVertices} =
    functions /@ {
      "TokenCount", "DirectlyMergedTokens", "TokenVertices", "EventRuleIndices", "EventInputs", "EventOutputs",
      "Merge", "IdentifyVertices"};
  directTokenCount = Function[{representatives}, CountDistinct[representatives[[directlyMergedTokens]]]];
  stepCount = 0;
  addSteps = Function[{count},
    If[(stepCount += count) > maxStepCount, throw[Failure["tooManySearchSteps", <|"count" -> maxStepCount|>]]]];
  (* A step of the search is a deduplication that is made and checked. *)
  allowedQ = Function[{representatives, forbiddenPairs},
    addSteps[1];
    NoneTrue[forbiddenPairs, SameQ @@ representatives[[#]] &] && predicateQ[representatives]];

  (* <|{class1, class2} -> {pair, base with the pair merged}, ...|> for all classes of the base that can be merged.
     Pairs between the same classes give the same deduplication, so only one of them is kept. *)
  candidatesOf = Function[{base, pairs, forbiddenPairs},
    Module[{candidates = <||>},
      Scan[
        Function[{pair},
          With[{classes = Sort[base[[pair]]]},
            If[!SameQ @@ classes && !KeyExistsQ[candidates, classes],
              With[{merged = merge[base, {pair}]},
                candidates[classes] = If[allowedQ[merged, forbiddenPairs], {pair, merged}, None]
              ]
            ]
          ]
        ],
        pairs];
      DeleteCases[candidates, None]
    ]
  ];

  mergeCandidates = Function[{base, candidates}, merge[base, Values[candidates][[All, 1]]]];

  (* {classes of the base that can be merged with other classes, their adjacency matrix} *)
  mergeableClasses = Function[{candidates},
    With[{classes = Union @ Catenate[Keys[candidates]]},
      {classes,
       Normal @ SparseArray[
         Catenate[{#, Reverse[#]} & /@
           Map[AssociationThread[classes -> Range[Length[classes]]], Keys[candidates], {2}]] -> 1,
         {Length[classes], Length[classes]}]}
    ]
  ];

  (* Classes that cannot be merged stay different, so the size of any set of such classes is a lower bound for the
     number of tokens. The set is made by taking the class that can be merged with the fewest others until no classes
     are left. *)
  fewestTokensBound = Function[{base, candidates},
    Module[{classes, adjacencyMatrix, remainingClasses, count, class},
      {classes, adjacencyMatrix} = mergeableClasses[candidates];
      count = directTokenCount[base] - Length[classes];
      remainingClasses = ConstantArray[1, Length[classes]];
      While[Total[remainingClasses] > 0,
        class = First @ Ordering[adjacencyMatrix . remainingClasses + Length[classes] (1 - remainingClasses), 1];
        remainingClasses = remainingClasses (1 - adjacencyMatrix[[class]]);
        remainingClasses[[class]] = 0;
        ++count;
      ];
      count
    ]
  ];

  (* Splits candidates into groups such that merging candidates of a group changes neither what merging candidates of
     the other groups does, nor whether the result is valid. top is the base with all candidates merged, and its
     classes that have multiple classes of the base are split into groups, because candidates only merge tokens
     inside of them. Two classes are in the same group if either
     - they have tokens with vertices that are identified in top and not in the base, because vertices are only
       identified in a deduplication between the base and top through such tokens, or
     - they have inputs or outputs of events that are the same in top and not in the base, because such events can
       become the same only once all of their inputs are merged. *)
  independentCandidates = Function[{base, candidates, top},
    Module[{baseVertices, topVertices, mergedTokens, classesWithSameVertices, classesWithSameEvents, groups},
      {baseVertices, topVertices} = identifyVertices[#, False] & /@ {base, top};
      mergedTokens = Pick[Range[tokenCount], Unitize[base - top], 1];
      classesWithSameVertices = Values @ Merge[
        Catenate[
          Function[{token},
            MapThread[
              If[baseVertices[[#1]] =!= baseVertices[[#2]], topVertices[[#1]] -> top[[token]], Nothing] &,
              {tokenVertices[[token]], tokenVertices[[top[[token]]]]}]] /@ mergedTokens],
        Union];
      classesWithSameEvents = Function[{events},
        Union @ Catenate[
          Function[{eventTokens},
            If[SameQ @@ base[[#]], Nothing, top[[First[#]]]] & /@ Transpose[eventTokens[[events]]]] /@
              {eventInputs, eventOutputs}]] /@ Select[
          GatherBy[Range[Length[eventInputs]], {eventRuleIndices[[#]], top[[eventInputs[[#]]]]} &], Length[#] > 1 &];
      groups = ConnectedComponents @ Graph[
        Union[top[[mergedTokens]]],
        Catenate[UndirectedEdge @@@ Partition[#, 2, 1] & /@ Join[classesWithSameVertices, classesWithSameEvents]]];
      (* Classes that are only merged because other classes are have no candidates. *)
      DeleteCases[Function[{group}, KeySelect[candidates, MemberQ[group, top[[First[#]]]] &]] /@ groups, <||>]
    ]
  ];

  combine = Function[{deduplicationLists},
    addSteps[Times @@ Length /@ deduplicationLists];
    Fold[merge[#1, Select[Transpose[{Range[tokenCount], #2}], Apply[Unequal]]] &] /@ Tuples[deduplicationLists]];

  (* {token count, deduplications}: the deduplications with the fewest tokens made from the base by merging
     candidates and no forbiddenPairs, or {Infinity, {}} if they have more than maxTokenCount tokens.

     A group of candidates is searched by first merging a pair, and then forbidding it. All pairs of one class are
     tried before the pairs of the others, because once all of them are forbidden, the class cannot be merged at
     all, which fewestTokensBound counts. The class with the fewest pairs is taken, and of its pairs the one that
     merges the most, so that deduplications with few tokens are found early and the rest of the search is cut.

     One of multiple groups is only searched for the deduplications that can still fit into maxTokenCount given what
     is found in the previous groups, and what can be merged at best in the next ones.

     The search is passed to itself as an argument. Variables that refer to themselves are not always removed (it is
     a limitation of Wolfram Language), which would leave all variables of this function defined after every call. *)
  fewestSearch = Function[{search, base, candidates, forbiddenPairs, maxTokenCount},
    Module[{
        top, groups, classes, adjacencyMatrix, class, pair, merged, withPair, withoutPair, baseTokenCount,
        bestMergedCounts, results = {}},
      Which[
        Length[candidates] == 0,
          {directTokenCount[base], {base}},
        top = mergeCandidates[base, candidates];
            allowedQ[top, forbiddenPairs] && slowPredicateQ[top],
          {directTokenCount[top], {top}},
        fewestTokensBound[base, candidates] > maxTokenCount,
          {Infinity, {}},
        Length[groups = If[independentQ, independentCandidates[base, candidates, top], {candidates}]] > 1,
          baseTokenCount = directTokenCount[base];
          bestMergedCounts = baseTokenCount - (fewestTokensBound[base, #] & /@ groups);
          Do[
            AppendTo[
              results,
              search[
                search,
                base,
                groups[[index]],
                forbiddenPairs,
                maxTokenCount + Total[baseTokenCount - results[[All, 1]]] +
                  Total[bestMergedCounts[[index + 1 ;;]]]]];
            If[results[[-1, 1]] === Infinity, Break[]],
            {index, Length[groups]}];
          If[results[[-1, 1]] === Infinity,
            {Infinity, {}},
            {baseTokenCount - Total[baseTokenCount - results[[All, 1]]], combine[results[[All, 2]]]}
          ],
        True,
          {classes, adjacencyMatrix} = mergeableClasses[candidates];
          class = classes[[First @ Ordering[Total[adjacencyMatrix], 1]]];
          {pair, merged} = First @ MinimalBy[
            Values @ KeySelect[candidates, MemberQ[#, class] &], directTokenCount[Last[#]] &, 1];
          withPair = If[slowPredicateQ[merged],
            search[
              search,
              merged,
              candidatesOf[merged, Values[candidates][[All, 1]], forbiddenPairs],
              forbiddenPairs,
              maxTokenCount],
            {Infinity, {}}
          ];
          (* If one deduplication is enough, the others should have fewer tokens than it does. *)
          withoutPair = search[
            search,
            base,
            Select[candidates, !SameQ @@ Last[#][[pair]] &],
            Append[forbiddenPairs, pair],
            Min[maxTokenCount, First[withPair] - If[fewestTokens === First, 1, 0]]];
          Which[
            First[withoutPair] < First[withPair],
              withoutPair,
            fewestTokens =!= First && First[withoutPair] === First[withPair],
              {First[withPair], Join[Last[withPair], Last[withoutPair]]},
            True,
              withPair
          ]
      ]
    ]
  ];

  (* All deduplications made from the base by merging candidates to which no candidate can be added.

     A group of candidates is searched by adding pairs one at a time (Lawler, Lenstra, Rinnooy Kan 1980). The
     family is all maximal deduplications made of the pairs added so far, so it never has more deduplications than
     there are in the end, and no deduplication is found that is later thrown away. A pair is merged in the
     deduplications of the family where that is allowed. The other ones stay, and the new maximal deduplications
     with that pair merge a part of what one of them does, which is a smaller search of the same kind.

     The search is passed to itself for the same reason as in fewestSearch. *)
  maximalSearch = Function[{search, base, candidates},
    Module[{top, groups, family, addedPairs, newFamily, pair, merged, withPair},
      Which[
        Length[candidates] == 0,
          {base},
        top = mergeCandidates[base, candidates];
            allowedQ[top, {}],
          {top},
        Length[groups = If[independentQ, independentCandidates[base, candidates, top], {candidates}]] > 1,
          combine[search[search, base, #] & /@ groups],
        True,
          family = <|base -> True|>;
          addedPairs = {};
          Scan[
            Function[{candidate},
              {pair, merged} = candidate;
              newFamily = <||>;
              Scan[
                Function[{deduplication},
                  Which[
                    SameQ @@ deduplication[[pair]],
                      newFamily[deduplication] = True,
                    withPair = merge[deduplication, {pair}];
                        allowedQ[withPair, {}],
                      newFamily[withPair] = True,
                    True,
                      newFamily[deduplication] = True;
                      (* The ones found with the pair are maximal among the pairs deduplication merges, so only
                         the other pairs can still be added to them. *)
                      Scan[
                        Function[{newDeduplication},
                          If[!KeyExistsQ[newFamily, newDeduplication] &&
                              NoneTrue[
                                addedPairs,
                                !SameQ @@ deduplication[[#]] && !SameQ @@ newDeduplication[[#]] &&
                                  allowedQ[merge[newDeduplication, {#}], {}] &],
                            newFamily[newDeduplication] = True
                          ]
                        ],
                        search[
                          search,
                          merged,
                          candidatesOf[merged, Select[addedPairs, SameQ @@ deduplication[[#]] &], {}]]]
                  ]
                ],
                Keys[family]];
              family = newFamily;
              AppendTo[addedPairs, pair];
            ],
            Values[candidates]];
          Keys[family]
      ]
    ]
  ];

  With[{candidates = candidatesOf[Range[tokenCount], allowedPairs, {}]},
    If[fewestTokens =!= False,
      Last @ fewestSearch[fewestSearch, Range[tokenCount], candidates, {}, Infinity],
      maximalSearch[maximalSearch, Range[tokenCount], candidates]
    ]
  ]
];
