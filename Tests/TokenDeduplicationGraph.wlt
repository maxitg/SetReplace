<|
  "TokenDeduplicationGraph" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      generate[rules_, init_, generation_] :=
        GenerateMultihistory[HypergraphSubstitutionSystem[rules], MaxGeneration -> generation] @ init;

      maximalVertices[graph_] := Sort @ Select[VertexList[graph], VertexOutDegree[graph, #] === 0 &];
      (* One of the deduplications with the fewest tokens, which has no public function yet. *)
      anyFewestTokensDeduplication[multihistory_, generation_, allGenerationsQ_] :=
        SetReplace`PackageScope`maximalTokenDeduplications[
          Last[multihistory], generation, 100000, First, allGenerationsQ]["MergedTokens"];
      tokenCount[multihistory_] := Last[multihistory]["Expressions"]["Length"];

      $binaryTreeRule = {{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}};
      $cycleRule = {{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}};
      (* Two rules make alternating paths of two kinds of hyperedges, and two rules merge them back. *)
      $alternativesRules = {
        {{1, 2}} -> {{1, 3, 3}, {3, 2, 2}}, {{1, 2}} -> {{1, 3, 3, 3}, {3, 2, 2, 2}},
        {{1, 2, 2}} -> {{1, 2}}, {{1, 2, 2, 2}} -> {{1, 2}}};
      $systems = {
        {$binaryTreeRule, {{1, 2}, {1, 3}}, 2, 1},
        {$cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 2, 1},
        {$alternativesRules, {{1, 2}}, 3, 3},
        {{{1}} -> {{1}, {2, 2}}, {{1}}, 4, 4},
        {{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}, {4, 5}}, 4, 4},
        (* Some of its deduplications are not valid for all generations, while all of their pairs of tokens are. *)
        {{{3, 1}, {2, 3}} -> {{2, 3}, {3, 2}, {3, 4}}, {{1, 1}, {1, 1}}, 1, 1}};
    ),
    "tests" -> With[{
        binaryTreeRule = $binaryTreeRule, cycleRule = $cycleRule, alternativesRules = $alternativesRules,
        systems = $systems}, {
      testSymbolLeak[TokenDeduplicationGraph[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 1]],
      testSymbolLeak[MaximalTokenDeduplications[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 1]],

      (* Arguments *)

      With[{
          multihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2],
          maxEventsMultihistory =
            GenerateMultihistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxEvents -> 3] @ {{1, 2}, {1, 3}},
          singleHistory =
            GenerateSingleHistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxGeneration -> 2] @ {{1, 2}, {1, 3}},
          foldedMultihistory = DeduplicateTokens[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 4, 7],
          multisetMultihistory =
            GenerateMultihistory[MultisetSubstitutionSystem[{{a_, b_}} :> {{b, a}}], MaxGeneration -> 1] @ {{1, 2}}}, {
        testUnevaluated[#[multihistory, 1, 2], {#::unexpectedArguments}],
        testUnevaluated[#[multihistory, -1], {#::invalidGeneration}],
        testUnevaluated[#[multihistory, x], {#::invalidGeneration}],
        testUnevaluated[#[multihistory, 1, "$$$invalid$$$" -> 1], {#::optx}],
        testUnevaluated[#[multihistory, MaxItems -> 3], {#2}],
        testUnevaluated[#[multihistory, "AllGenerations" -> 1], {#::invalidAllGenerations}],
        testUnevaluated[
          MaximalTokenDeduplications[multihistory, "FewestTokens" -> 1],
          {MaximalTokenDeduplications::invalidFewestTokens}],
        testUnevaluated[#[cookie], {}], (* might be an operator form *)
        testUnevaluated[#[1] @ cookie, {#::unknownObject}],

        (* Incomplete and folded multihistories *)
        testUnevaluated[#[maxEventsMultihistory], {#::incompleteMultihistory}],
        testUnevaluated[#[singleHistory], {#::incompleteMultihistory}],
        testUnevaluated[#[foldedMultihistory], {#::foldedMultihistory}],
        VerificationTest[#[Unfold @ foldedMultihistory, 1], #[multihistory, 1]],

        (* Other systems *)
        testUnevaluated[#[multisetMultihistory], {#::noPropertyPath}]
      }] & @@@ {
        {TokenDeduplicationGraph, TokenDeduplicationGraph::tooManyDeduplications},
        {MaximalTokenDeduplications, MaximalTokenDeduplications::tooManySearchSteps}},

      (* The graph *)

      (* Only the outputs of the two events with new vertices at the same positions, and the hyperedges that the rule
         keeps, can be merged in the first generation, and these three merges are independent. *)
      With[{graph = TokenDeduplicationGraph[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 1]}, {
        VerificationTest[
          Sort @ VertexList[graph],
          Sort[Sort /@ Subsets[{{1, 3}, {2, 6}, {4, 7}}]]],
        VerificationTest[
          Sort[EdgeList[graph]],
          Sort[DirectedEdge @@@ Select[
            Tuples[Sort /@ Subsets[{{1, 3}, {2, 6}, {4, 7}}], 2],
            Length[#[[2]]] === Length[#[[1]]] + 1 && SubsetQ[#[[2]], #[[1]]] &]]],
        VerificationTest[
          AnnotationValue[{graph, #}, VertexWeight] & /@ {{}, {{4, 7}}, {{1, 3}, {2, 6}, {4, 7}}}, {20, 19, 17}],
        VerificationTest[maximalVertices[graph], {{{1, 3}, {2, 6}, {4, 7}}}]
      }],

      VerificationTest[
        VertexList @ TokenDeduplicationGraph[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 0], {{}}],

      VerificationTest[
        Options[
          TokenDeduplicationGraph[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 1, VertexLabels -> Automatic],
          VertexLabels],
        {VertexLabels -> {Automatic}}],

      (* All tokens of the cycle are merged into the initial ones, also if the multihistory is extended. *)
      VerificationTest[
        MaximalTokenDeduplications[generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, #], 1],
        {{{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}}] & /@ {1, 2, 3},

      VerificationTest[
        tokenCount @ DeduplicateTokens[
          #, First @ MaximalTokenDeduplications[#, 1]] & @ generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 3],
        3],

      (* There can be multiple maximal deduplications with different numbers of tokens. *)
      VerificationTest[
        Tally[
          tokenCount[DeduplicateTokens[#, #2, "AllGenerations" -> False]] & @@@
            Thread[{#, MaximalTokenDeduplications[#, "AllGenerations" -> False]}] & @
              generate[alternativesRules, {{1, 2}}, 3]],
        {{15, 1}, {21, 18}}],

      (* All generations *)

      (* Two of the maximal deduplications are not valid if the multihistory is continued, which the two later
         generations show. The same deduplications are found from the first three generations. *)
      With[{
          multihistory = generate[alternativesRules, {{1, 2}}, 3],
          laterMultihistory = generate[alternativesRules, {{1, 2}}, 5]}, {
        VerificationTest[Length @ MaximalTokenDeduplications[multihistory], 17],
        VerificationTest[
          VertexCount /@ {
            TokenDeduplicationGraph[multihistory, "AllGenerations" -> False], TokenDeduplicationGraph[multihistory]},
          {393, 385}],
        VerificationTest[
          MaximalTokenDeduplications[laterMultihistory, 3],
          MaximalTokenDeduplications[laterMultihistory, 3, "AllGenerations" -> False]],
        VerificationTest[
          Length @ Complement[
            MaximalTokenDeduplications[multihistory, "AllGenerations" -> False],
            MaximalTokenDeduplications[laterMultihistory, 3]],
          2],
        VerificationTest[
          TokenDeduplicationGraph[laterMultihistory, 3],
          TokenDeduplicationGraph[laterMultihistory, 3, "AllGenerations" -> False]],
        VerificationTest[MaximalTokenDeduplications[multihistory], MaximalTokenDeduplications[laterMultihistory, 3]],
        VerificationTest[
          Sort @ # @ TokenDeduplicationGraph[multihistory],
          Sort @ # @ TokenDeduplicationGraph[laterMultihistory, 3]] & /@ {VertexList, EdgeList}
      }],

      (* The hyperedges that the rule keeps are merged with the last generation of the multihistory, and the events
         that use them are not needed to find that these merges stay valid. *)
      With[{
          multihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, 1],
          laterMultihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2]}, {
        VerificationTest[
          Sort @ VertexList @ TokenDeduplicationGraph[multihistory, "AllGenerations" -> #],
          Sort[Sort /@ Subsets[{{1, 3}, {2, 6}, {4, 7}}]]] & /@ {True, False},
        VerificationTest[
          MaximalTokenDeduplications[multihistory, "AllGenerations" -> #], {{{1, 3}, {2, 6}, {4, 7}}}] & /@
            {True, False},
        VerificationTest[
          EdgeList @ TokenDeduplicationGraph[multihistory], EdgeList @ TokenDeduplicationGraph[laterMultihistory, 1]]
      }],

      (* Three of these deduplications stop being valid at generations 4 and 5, where the multihistory has 1,691 and
         90,611 tokens. *)
      With[{multihistory = generate[{{3, 1}, {2, 3}} -> {{2, 3}, {3, 2}, {3, 4}}, {{1, 1}, {1, 2}}, 1]}, {
        VerificationTest[
          Complement[
            VertexList @ TokenDeduplicationGraph[multihistory, "AllGenerations" -> False],
            VertexList @ TokenDeduplicationGraph[multihistory]],
          {{{1, 3}, {2, 5}}, {{1, 4}, {2, 5}}, {{2, 5}, {1, 3, 4}}}],
        VerificationTest[MaximalTokenDeduplications[multihistory], {{{1, 3, 4}}, {{2, 5}, {3, 4}}}],
        VerificationTest[MaximalTokenDeduplications[multihistory, "AllGenerations" -> False], {{{2, 5}, {1, 3, 4}}}]
      }],

      (* The check for all generations is a search, which is limited by the number of its states. *)
      With[{multihistory = generate[{{{1, 1}} -> {{1, 1}}, {{1}} -> {{1}, {2, 2}}}, {{1, 1}, {2}}, 2]},
        Block[{SetReplace`PackageScope`$deduplicationMaxStateCount = 0}, {
          testUnevaluated[#[multihistory], {#::notCheckedDeduplication}],
          VerificationTest[Head[#[multihistory, "AllGenerations" -> False]] =!= #]
        }] & /@ {TokenDeduplicationGraph, MaximalTokenDeduplications}
      ],

      (* Merging the hyperedge {1} with its copies of the last generation is not valid in the next generation. *)
      With[{multihistory = generate[{{1}} -> {{1}, {2, 2}}, {{1}}, 4]}, {
        VerificationTest[VertexList @ TokenDeduplicationGraph[multihistory], {{}}],
        VerificationTest[MaximalTokenDeduplications[multihistory], {{}}],
        VerificationTest[
          MaximalTokenDeduplications[multihistory, "AllGenerations" -> False], {{{1, 8}}, {{2, 8}}, {{4, 8}}, {{6, 8}}}]
      }],

      (* All deduplications of the cycle are valid for all generations, and the multihistory of the shortcuts has no
         matches left. *)
      Function[{rules, init, generation, mergedGeneration},
        With[{multihistory = generate[rules, init, generation]}, {
          VerificationTest[
            TokenDeduplicationGraph[multihistory, mergedGeneration],
            TokenDeduplicationGraph[multihistory, mergedGeneration, "AllGenerations" -> False]],
          VerificationTest[
            MaximalTokenDeduplications[multihistory, mergedGeneration],
            MaximalTokenDeduplications[multihistory, mergedGeneration, "AllGenerations" -> False]]
        }]
      ] @@@ {
        {cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 2, 1},
        {{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}, {4, 5}}, 4, 4}},

      (* Maximal deduplications are the vertices of the graph with no outgoing edges, they are accepted by
         DeduplicateTokens, unfold to the original multihistory, and no pair of tokens can be merged in them. *)
      Function[{rules, init, generation, mergedGeneration},
        With[{multihistory = generate[rules, init, generation]}, {
          VerificationTest[
            Sort @ MaximalTokenDeduplications[multihistory, mergedGeneration],
            maximalVertices @ TokenDeduplicationGraph[multihistory, mergedGeneration]],
          VerificationTest[
            Unfold[DeduplicateTokens[multihistory, #]] & /@
              VertexList @ TokenDeduplicationGraph[multihistory, mergedGeneration],
            {multihistory...},
            SameTest -> MatchQ],
          VerificationTest[
            AnnotationValue[{#, VertexList[#]}, VertexWeight] & @
              TokenDeduplicationGraph[multihistory, mergedGeneration],
            tokenCount[DeduplicateTokens[multihistory, #]] & /@
              VertexList @ TokenDeduplicationGraph[multihistory, mergedGeneration]]
        }]
      ] @@@ systems,

      (* Fewest tokens *)

      (* The deduplications with the fewest tokens are the first maximal ones. *)
      Function[{rules, init, generation, mergedGeneration},
        With[{multihistory = generate[rules, init, generation]}, {
          VerificationTest[
            MaximalTokenDeduplications[multihistory, mergedGeneration, "FewestTokens" -> True, "AllGenerations" -> #],
            First @ SplitBy[
              MaximalTokenDeduplications[multihistory, mergedGeneration, "AllGenerations" -> #],
              Total[Length /@ # - 1] &]],
          VerificationTest[
            anyFewestTokensDeduplication[multihistory, mergedGeneration, #],
            {Alternatives @@ MaximalTokenDeduplications[
              multihistory, mergedGeneration, "FewestTokens" -> True, "AllGenerations" -> #]},
            SameTest -> MatchQ]
        } & /@ {True, False}]
      ] @@@ systems,

      (* They are found in multihistories that have too many maximal deduplications to list. *)
      With[{multihistory = generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 3]}, {
        VerificationTest[
          Sort[Length /@ #] & /@ MaximalTokenDeduplications[multihistory, "FewestTokens" -> True], {{27, 27, 27}}],
        testUnevaluated[
          MaximalTokenDeduplications[multihistory, MaxItems -> 10000],
          {MaximalTokenDeduplications::tooManySearchSteps}]
      }],

      VerificationTest[
        Total[Length /@ # - 1] & /@ MaximalTokenDeduplications[
          generate[binaryTreeRule, {{1, 2}, {1, 3}}, 3], "FewestTokens" -> True],
        {33, 33}],

      (* There can be many deduplications with the fewest tokens, and one of them is found without the others. *)
      With[{multihistory = generate[{{3, 1}, {2, 3}} -> {{2, 3}, {3, 2}, {3, 4}}, {{1, 1}, {1, 2}}, 2]}, {
        VerificationTest[
          tokenCount[DeduplicateTokens[multihistory, #, "AllGenerations" -> False]] & /@
            MaximalTokenDeduplications[multihistory, "FewestTokens" -> True, "AllGenerations" -> False],
          {3, 3, 3}],
        VerificationTest[
          tokenCount[DeduplicateTokens[multihistory, #]] & /@
            anyFewestTokensDeduplication[multihistory, Infinity, True],
          {5}]
      }],

      With[{multihistory = generate[{{3, 1}, {2, 3}} -> {{2, 3}, {3, 2}, {3, 4}}, {{1, 2}, {2, 1}}, 2]},
        VerificationTest[
          tokenCount[DeduplicateTokens[multihistory, #, "AllGenerations" -> False]] & /@
            anyFewestTokensDeduplication[multihistory, Infinity, False],
          {7}]
      ],

      (* DeduplicateTokens accepts the deduplications that are valid up to the generation of the multihistory if and
         only if they are vertices of the graph. *)
      Function[{rules, init, generation, mergedGeneration},
        With[{multihistory = generate[rules, init, generation]},
          VerificationTest[
            Select[
              VertexList @ TokenDeduplicationGraph[multihistory, mergedGeneration, "AllGenerations" -> False],
              Head[Quiet @ DeduplicateTokens[multihistory, #]] === Multihistory &],
            VertexList @ TokenDeduplicationGraph[multihistory, mergedGeneration]]
        ]
      ] @@@ Join[systems, {{binaryTreeRule, {{1, 2}, {1, 3}}, 1, 1}, {cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 3, 1}}],

      (* The pairs of tokens that DeduplicateTokens accepts are the ones merged in some vertex of the graph. *)
      Function[{rules, init, generation},
        With[{multihistory = generate[rules, init, generation]},
          Function[{allGenerationsQ},
            VerificationTest[
              Select[
                Subsets[Range[tokenCount[multihistory]], {2}],
                Function[{tokens},
                  Head[
                    Quiet @ DeduplicateTokens[
                      multihistory, tokens[[1]], tokens[[2]], "AllGenerations" -> allGenerationsQ]] === Multihistory]],
              Union @ Catenate[
                Catenate /@ Map[
                  Subsets[#, {2}] &,
                  VertexList @ TokenDeduplicationGraph[multihistory, "AllGenerations" -> allGenerationsQ],
                  {2}]]]
          ] /@ {True, False}
        ]
      ] @@@ {
        {binaryTreeRule, {{1, 2}, {1, 3}}, 1},
        {cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 1},
        {{{1}} -> {{1}, {2, 2}}, {{1}}, 4},
        {{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}, {4, 5}}, 4}}
    }]
  |>
|>
