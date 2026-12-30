<|
  (* These tests are specifically for pattern matching left-hand sides of the rules in both implementations. *)
  "hypergraphMatching" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];

      (* Assign variables that ToPatternRules would use to confuse setSubstitutionSystem as much as possible. *)
      v1 = v2 = v3 = v4 = v5 = 1;

      $graphsForMatching = {
        {{1, 2}, {2, 3}, {3, 4}, {4, 5}},
        {{1, 2}, {2, 3}, {3, 4}, {4, 1}},
        {{1, 2}, {2, 3}, {3, 4}, {1, 5}},
        {{2, 3}, {3, 1}, {4, 2}, {4, 5}},
        {{1, 5}, {2, 1}, {2, 3}, {2, 4}, {2, 5}, {3, 1}, {4, 2}, {4, 5}}
      };

      $methods = {"Symbolic", "LowLevel", MultisetSubstitutionSystem};

      matchingFunction[method_String] := SetReplace[#Init, ToPatternRules[#HypergraphRule], Method -> method] === {} &;

      (* This will not be necessary once we have properties. *)
      multisetTokenEventData[rule_, parameters___][init_] := Last @ SetReplaceTypeConvert[TokenEventSystem] @
        GenerateMultihistory[MultisetSubstitutionSystem[ToPatternRules[rule]], parameters] @ init;

      matchingFunction[MultisetSubstitutionSystem] =
        Length[multisetTokenEventData[#HypergraphRule][#Init]["EventRuleIndices"]] > 1 &;

      (* Stricter than Not @* matchingFunction, which is also True if the evaluation fails. *)
      noMatchFunction[method_String] :=
        SetReplace[#Init, ToPatternRules[#HypergraphRule], Method -> method] === #Init &;

      noMatchFunction[MultisetSubstitutionSystem] =
        Length[multisetTokenEventData[#HypergraphRule][#Init]["EventRuleIndices"]] === 1 &;

      graphFromHyperedges[edges_] := Graph[UndirectedEdge @@@ Flatten[Partition[#, 2, 1] & /@ edges, 1]];

      randomConnectedGraphs[edgeCount_, edgeLength_, graphCount_] := (
        #[[All, 1]] & @ Select[#[[2]] &] @ Map[
          {#, ConnectedGraphQ @ graphFromHyperedges @ #} &,
          BlockRandom[
            Table[
              With[{k = edgeCount}, Table[RandomInteger[edgeLength k], k, edgeLength]],
              graphCount],
            RandomSeeding -> ToString[{"randomConnectedGraphs", edgeCount, edgeLength, graphCount}]]]
      );

      (* Here we generate random graphs and try replacing them to nothing *)
      randomSameGraphMatchTestsWithFunction[edgeCount_, edgeLength_, graphCount_, testFunction_] := ModuleScope[
        tests = randomConnectedGraphs[edgeCount, edgeLength, graphCount];
        Map[
          With[{set1 = #[[1]], set2 = #[[2]]},
            VerificationTest[testFunction[<|"Init" -> set1, "HypergraphRule" -> (set2 -> {})|>]]] &,
          BlockRandom[
            {#, RandomSample[#]} & /@ tests,
            RandomSeeding -> ToString[{"randomSameGraphMatchTest", edgeCount, edgeLength, graphCount, method}]]]
      ];

      randomSameGraphMatchTests[edgeCount_, edgeLength_, graphCount_, method_] :=
        randomSameGraphMatchTestsWithFunction[edgeCount, edgeLength, graphCount, matchingFunction[method]];

      (* Here we generate pairs of different graphs, and check they are not being matched *)
      randomDistinctGraphMatchTestsWithFunction[edgeCount_, edgeLength_, graphCount_, testFunction_] := ModuleScope[
        tests = Select[!IsomorphicGraphQ @@ (graphFromHyperedges /@ #) &]
          @ Partition[
            Select[SimpleGraphQ @* graphFromHyperedges]
              @ randomConnectedGraphs[edgeCount, edgeLength, graphCount],
            2];
        Map[
          (* degenerate graphs can still match if not isomorphic, i.e., {{0, 0}} will match {{0, 1}},
             that's why we need to try replacing both ways *)
          With[{set1 = #[[1]], set2 = #[[2]]},
            VerificationTest[testFunction[<|"Init" -> set1, "HypergraphRule" -> (set2 -> {})|>] ||
                             testFunction[<|"Init" -> set2, "HypergraphRule" -> (set1 -> {})|>]]] &,
          tests]
      ];

      randomDistinctGraphMatchTests[edgeCount_, edgeLength_, graphCount_, method_] :=
        randomDistinctGraphMatchTestsWithFunction[edgeCount, edgeLength, graphCount, Not @* matchingFunction[method]];

      (* Here we make initial condition degenerate, and check it still matches, i.e.,
         {{0, 0}} should still match {{0, 1}} *)
      randomDegenerateGraphMatchTestsWithFunction[edgeCount_, edgeLength_, graphCount_, testFunction_] := ModuleScope[
        tests = randomConnectedGraphs[edgeCount, edgeLength, graphCount];
        Map[
          With[{set1 = #[[1]], identifiedVertex1 = #[[2]], identifiedVertex2 = #[[3]], set2 = #[[4]]},
            VerificationTest[
              testFunction[
                <|"Init" -> set1 /. identifiedVertex1 -> identifiedVertex2, "HypergraphRule" -> (set2 -> {})|>]]] &,
          BlockRandom[
            {#, RandomChoice[Flatten[#]], RandomChoice[Flatten[#]], RandomSample[#]} & /@ tests,
            RandomSeeding -> ToString[{"randomDegenerateGraphMatchTest", edgeCount, edgeLength, graphCount, method}]]]
      ];

      randomDegenerateGraphMatchTests[edgeCount_, edgeLength_, graphCount_, method_] :=
        randomDegenerateGraphMatchTestsWithFunction[edgeCount, edgeLength, graphCount, matchingFunction[method]];

      (* Here we make the rule degenerate instead, and check it no longer matches, i.e., {{0, 0}} -> {} should not match
         {{0, 1}}. The rule uses up all hyperedges but has fewer vertices, so it can never match. Unlike two random
         graphs, the rule and the init are almost the same here, so the match has to check every repeated vertex. *)
      randomDegenerateRuleMatchTests[edgeCount_, edgeLength_, graphCount_, method_] := ModuleScope[
        tests = Select[Length[Union @@ #] >= 2 &] @ randomConnectedGraphs[edgeCount, edgeLength, graphCount];
        Map[
          With[{set1 = #[[1]], identifiedVertex1 = #[[2, 1]], identifiedVertex2 = #[[2, 2]], set2 = #[[3]]},
            VerificationTest[
              noMatchFunction[method][
                <|"Init" -> set1, "HypergraphRule" -> ((set2 /. identifiedVertex1 -> identifiedVertex2) -> {})|>]]] &,
          BlockRandom[
            {#, RandomSample[Union @@ #, 2], RandomSample[#]} & /@ tests,
            RandomSeeding -> ToString[{"randomDegenerateRuleMatchTest", edgeCount, edgeLength, graphCount}]]]
      ];
    ),
    "tests" -> {
      (** Complex matching **)

      Function[{graph, method},
          VerificationTest[matchingFunction[method][<|"Init" -> graph, "HypergraphRule" -> (graph -> {})|>]]] @@@
        Tuples[{$graphsForMatching, $methods}],

      Function[{method},
        Function[{init, hypergraphRule},
            VerificationTest[matchingFunction[method][<|"Init" -> init, "HypergraphRule" -> hypergraphRule|>]]] @@@
          {{{{1, 2}, {2, 3, 4}}, {{2, 3, 4}, {1, 2}} -> {}},
          {{{1, 2}, {2, 2, 3}}, {{2, 3, 4}, {1, 2}} -> {}},
          {{{1, 2}, {2, 1, 3}}, {{2, 3, 4}, {1, 2}} -> {}}}] /@ $methods,

      VerificationTest[
          Not @
            matchingFunction[#][
              <|"Init" -> {{1, 2}, {1, 1, 3}}, "HypergraphRule" -> ({{2, 3, 4}, {1, 2}} -> {})|>]] & /@
        $methods,

      VerificationTest[
        SetReplace[
          {{1, 2}, {2, 1}},
          ToPatternRules[{{1, 2}, {2, 3}} -> {{1, 3}}],
          1,
          Method -> #],
        {{1, 1}}
      ] & /@ {"LowLevel", "Symbolic"},

      VerificationTest[
        multisetTokenEventData[{{1, 2}, {2, 3}} -> {{1, 3}}, MaxEvents -> 1][{{1, 2}, {2, 1}}]["Tokens"],
        {{1, 2}, {2, 1}, {1, 1}}
      ],

      (* Each of these pairs only matches with a single order of 6 hyperedges out of 720. The random tests are unlikely
         to need a particular order, so they can miss it if only a few are skipped. These are the last order, and the
         first ones in blocks of 128, where mistakes are more likely. "Symbolic" reorders the rule, and
         MultisetSubstitutionSystem reorders the init, so each pair is tested both ways. *)
      With[{path = Partition[Range[7], 2, 1]},
        Function[{reorderedPath, method}, {
            VerificationTest[
              matchingFunction[method][<|"Init" -> reorderedPath, "HypergraphRule" -> (path -> {})|>]],
            VerificationTest[
              matchingFunction[method][<|"Init" -> path, "HypergraphRule" -> (reorderedPath -> {})|>]]}] @@@
          Tuples[{Permutations[path][[{129, 257, 385, 513, 641, 720}]], $methods}]
      ],

      (* Repeated hyperedges and vertices of a large degree are too rare in the random tests with 6 hyperedges. *)
      Function[{graph, method},
          VerificationTest[
            matchingFunction[method][<|"Init" -> graph, "HypergraphRule" -> (Reverse[graph] -> {})|>]]] @@@
        Tuples[{
          {{{1, 2}, {1, 2}, {2, 3}, {3, 4}, {4, 5}, {5, 6}}, {{1, 2}, {1, 3}, {1, 4}, {5, 1}, {6, 1}, {7, 1}}},
          $methods}],

      (* If the hyperedges were lost instead of matched, the result would be {}, same as in the test above. *)
      VerificationTest[
        SetReplace[
          {{1, 2}, {1, 3}, {1, 4}, {5, 1}, {6, 1}, {7, 1}},
          ToPatternRules[{{7, 1}, {6, 1}, {5, 1}, {1, 4}, {1, 3}, {1, 2}} -> {{1, 1}}],
          Method -> #],
        {{1, 1}}
      ] & /@ {"LowLevel", "Symbolic"},

      Function[{method},
        Function[{init, hypergraphRule},
            VerificationTest[noMatchFunction[method][<|"Init" -> init, "HypergraphRule" -> hypergraphRule|>]]] @@@ {
          (* the hyperedge that is repeated in the rule is not repeated in the init *)
          {{{1, 2}, {7, 8}, {2, 3}, {3, 4}, {4, 5}, {5, 6}}, {{1, 2}, {1, 2}, {2, 3}, {3, 4}, {4, 5}, {5, 6}} -> {}},
          (* one of the hyperedges is not connected to the vertex of a large degree *)
          {{{1, 2}, {1, 3}, {1, 4}, {5, 1}, {6, 1}, {7, 8}}, {{1, 2}, {1, 3}, {1, 4}, {5, 1}, {6, 1}, {7, 1}} -> {}},
          (* the long hyperedge is reversed or rotated, and the binary one fixes its direction *)
          {{{3, 2, 1}, {1, 2}}, {{1, 2, 3}, {1, 2}} -> {}},
          {{{2, 3, 1}, {1, 2}}, {{1, 2, 3}, {1, 2}} -> {}},
          {{{3, 1, 2}, {1, 2}}, {{1, 2, 3}, {1, 2}} -> {}},
          {{{4, 3, 2, 1}, {1, 2}}, {{1, 2, 3, 4}, {1, 2}} -> {}},
          {{{2, 3, 4, 1}, {1, 2}}, {{1, 2, 3, 4}, {1, 2}} -> {}}}] /@ $methods,

      (** Random tests **)

      (* "Symbolic" and MultisetSubstitutionSystem try hyperedges in every order, so most of their tests use
         4 hyperedges, which only have 24 orders. The tests with 6 hyperedges (720 orders) are slow, but are needed to
         check that not too many orders are skipped if there are more of them. *)

      randomSameGraphMatchTests[##, "LowLevel"] & @@@ {{10, 2, 10000}, {10, 3, 5000}, {10, 6, 1000}},
      {randomSameGraphMatchTests[##, "Symbolic"], randomSameGraphMatchTests[##, MultisetSubstitutionSystem]} & @@@
        {{6, 2, 500}, {6, 3, 50}, {6, 10, 10}},
      Function[{method},
        randomSameGraphMatchTests[##, method] & @@@ {{4, 2, 500}, {4, 3, 100}, {4, 10, 50}}] /@ $methods,

      randomDistinctGraphMatchTests[##, "LowLevel"] & @@@ {{10, 2, 10000}, {10, 3, 10000}, {10, 6, 10000}},
      {randomDistinctGraphMatchTests[##, "Symbolic"],
          randomDistinctGraphMatchTests[##, MultisetSubstitutionSystem]} & @@@
        {{6, 2, 500}, {6, 3, 500}, {6, 6, 500}},
      Function[{method},
        randomDistinctGraphMatchTests[##, method] & @@@ {{4, 2, 500}, {4, 3, 500}, {4, 6, 200}}] /@ $methods,

      randomDegenerateGraphMatchTests[##, "LowLevel"] & @@@ {{10, 2, 10000}, {10, 3, 5000}, {10, 6, 1000}},
      {randomDegenerateGraphMatchTests[##, "Symbolic"],
          randomDegenerateGraphMatchTests[##, MultisetSubstitutionSystem]} & @@@
        {{6, 2, 500}, {6, 3, 50}, {6, 10, 10}},
      Function[{method},
        randomDegenerateGraphMatchTests[##, method] & @@@ {{4, 2, 500}, {4, 3, 100}, {4, 10, 50}}] /@ $methods,

      Function[{method},
        randomDegenerateRuleMatchTests[##, method] & @@@ {{4, 2, 500}, {4, 3, 100}, {4, 10, 50}}] /@ $methods
    }
  |>
|>
