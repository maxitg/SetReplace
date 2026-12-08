<|
  "TokenDeduplicationGraph" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      generate[rules_, init_, generation_] :=
        GenerateMultihistory[HypergraphSubstitutionSystem[rules], MaxGeneration -> generation] @ init;

      maximalVertices[graph_] := Sort @ Select[VertexList[graph], VertexOutDegree[graph, #] === 0 &];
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
        {{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}, {4, 5}}, 4, 4}};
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
          tokenCount[DeduplicateTokens[#, #2]] & @@@ Thread[{#, MaximalTokenDeduplications[#]}] & @
            generate[alternativesRules, {{1, 2}}, 3]],
        {{15, 1}, {21, 18}}],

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

      (* The pairs of tokens that DeduplicateTokens accepts are the ones merged in some vertex of the graph. *)
      Function[{rules, init, generation},
        With[{multihistory = generate[rules, init, generation]},
          VerificationTest[
            Select[
              Subsets[Range[tokenCount[multihistory]], {2}],
              Head[Quiet @ DeduplicateTokens[multihistory, ##] & @@ #] === Multihistory &],
            Union @ Catenate[
              Catenate /@ Map[Subsets[#, {2}] &, VertexList @ TokenDeduplicationGraph[multihistory], {2}]]]
        ]
      ] @@@ {
        {binaryTreeRule, {{1, 2}, {1, 3}}, 1},
        {cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 1},
        {{{1}} -> {{1}, {2, 2}}, {{1}}, 4},
        {{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}, {4, 5}}, 4}}
    }]
  |>
|>
