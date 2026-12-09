<|
  "HypergraphSubstitutionSystemFolding" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];
      Global`hypergraphHistory = SetReplace`PackageScope`hypergraphHistory;

      (* This will not be necessary once we have properties. *)
      historyLists[Multihistory[_, data_]] := Normal /@ KeyDrop[data, "Rules"];
      tokenCount[multihistory_] := Last[multihistory]["Expressions"]["Length"];

      generate[rules_, init_, generation_] :=
        GenerateMultihistory[HypergraphSubstitutionSystem[rules], MaxGeneration -> generation] @ init;

      $binaryTreeRule = {{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}};
      $cycleRule = {{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}};
      $newVertexRule = {{1}} -> {{1}, {2, 2}};
      (* Two independent events create pairs of hyperedges, each of which can only be used together. *)
      $pairRules = {{{1}} -> {{1, 2}, {2, 1}}, {{1, 2}, {2, 1}} -> {{1}}};
      $systems = {
        {$binaryTreeRule, {{1, 2}, {1, 3}}, 3},
        {$cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 3},
        {$newVertexRule, {{1}}, 4},
        {$pairRules, {{1}, {1}}, 3},
        {{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}, {4, 5}}, 4},
        {{{{1, 2}} -> {{1, 3}, {3, 2}}, {{1, 2}, {2, 3}} -> {{1, 3}}}, {{1, 1}, {1, 1}}, 3},
        {{{1, 2, 2}} -> {{1, 2}, {2, 3, 3}}, {{a, a, a}}, 4}};
    ),
    "tests" -> With[{
        binaryTreeRule = $binaryTreeRule, cycleRule = $cycleRule, newVertexRule = $newVertexRule,
        pairRules = $pairRules, systems = $systems}, {
      testSymbolLeak[DeduplicateTokens[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 4, 7]],
      testSymbolLeak[Unfold[DeduplicateTokens[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 4, 7]]],

      (** Unfold **)

      (* Generated multihistories are not changed, in particular, the order of events and the names of the vertices are
         the same as in GenerateMultihistory. *)
      Function[{rules, init, generation},
        With[{multihistory = generate[rules, init, generation]}, {
          VerificationTest[Unfold[multihistory], multihistory],
          VerificationTest[Unfold[multihistory, generation], multihistory],
          VerificationTest[Unfold[multihistory, #], generate[rules, init, #]] & /@ Range[0, generation - 1]
        }]
      ] @@@ systems,

      VerificationTest[Unfold[#], #] & /@ {
        GenerateSingleHistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxGeneration -> 3] @ {{1, 2}, {1, 3}},
        GenerateMultihistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxEvents -> 4] @ {{1, 2}, {1, 3}},
        (* No matches are left. *)
        GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 3}}]] @ {{1, 2}, {2, 3}, {3, 4}}},

      (* A multihistory with no matches left can be unfolded to any generation. *)
      With[{
          multihistory = GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 3}}]] @
            {{1, 2}, {2, 3}, {3, 4}}},
        VerificationTest[Unfold[multihistory, #], multihistory] & /@ {3, 10, Infinity}
      ],

      With[{multihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2]}, {
        testUnevaluated[Unfold[multihistory, #], {Unfold::invalidGeneration}] & /@ {-1, "x", {1}},
        testUnevaluated[Unfold[multihistory, 1, 2], {Unfold::unexpectedArguments}],
        (* The multihistory has matches left, so it does not describe the later generations. *)
        testUnevaluated[Unfold[multihistory, #], {Unfold::notGeneratedGeneration}] & /@ {2.5, 3, Infinity},
        With[{folded = DeduplicateTokens[multihistory, 4, 7]},
          testUnevaluated[Unfold[folded, 3], {Unfold::notGeneratedGeneration}]
        ],
        VerificationTest[Unfold[1] @ multihistory, Unfold[multihistory, 1]],
        VerificationTest[Unfold[multihistory, 1.5], generate[binaryTreeRule, {{1, 2}, {1, 3}}, 1.5]]
      }],

      (** DeduplicateTokens **)

      With[{multihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2]}, {
        (* Arguments *)

        testUnevaluated[
          DeduplicateTokens[multihistory, ##], {DeduplicateTokens::invalidPropertyArgumentCount}] & @@@
            {{}, {1}, {4, 7, 4}},
        testUnevaluated[DeduplicateTokens[multihistory, 4, #], {DeduplicateTokens::invalidToken}] & /@
          {0, 21, -1, 1.5, "x", MultihistoryToken[21], MultihistoryEvent[1]},
        testUnevaluated[DeduplicateTokens[multihistory, #], {DeduplicateTokens::invalidTokenLists}] & /@
          {{4, 7}, {{4, 7}, 1}},
        testUnevaluated[DeduplicateTokens[multihistory, {{4, 21}}], {DeduplicateTokens::invalidToken}],
        testUnevaluated[
          DeduplicateTokens[multihistory, 4, 7, "AllGenerations" -> #], {DeduplicateTokens::invalidAllGenerations}] & /@
            {1, "x", Automatic},
        testUnevaluated[DeduplicateTokens[multihistory, 4, 7, "x" -> 1], {DeduplicateTokens::optx}],
        testUnevaluated[
          DeduplicateTokens[multihistory, 4, "AllGenerations" -> False],
          {DeduplicateTokens::invalidPropertyArgumentCount}],

        (* Merging *)

        (* Tokens {1, 4} and {1, 5} are merged, and the vertex 5 is renamed to 4 in all tokens. *)
        VerificationTest[
          historyLists @ DeduplicateTokens[multihistory, 4, 7],
          <|"TerminationReason" -> "Complete",
            "Expressions" -> {
              {1, 2}, {1, 3}, {1, 2}, {1, 4}, {3, 4}, {1, 3}, {2, 4}, {1, 2}, {1, 6}, {4, 6}, {1, 4}, {1, 7}, {2, 7},
              {1, 3}, {1, 8}, {4, 8}, {1, 4}, {1, 9}, {3, 9}},
            "EventRuleIndices" -> {0, 1, 1, 1, 1, 1, 1},
            "EventInputs" -> {{}, {1, 2}, {2, 1}, {3, 4}, {4, 3}, {6, 4}, {4, 6}},
            "EventOutputs" -> {{1, 2}, {3, 4, 5}, {6, 4, 7}, {8, 9, 10}, {11, 12, 13}, {14, 15, 16}, {17, 18, 19}},
            "EventGenerations" -> {0, 1, 1, 2, 2, 2, 2},
            "MaxGeneration" -> 2,
            "MaxDestroyerEvents" -> Infinity|>],

        VerificationTest[SetReplaceObjectType @ DeduplicateTokens[multihistory, 4, 7],
                         SetReplaceType[HypergraphSubstitutionSystem, 0]],

        VerificationTest[DeduplicateTokens[multihistory, ##], DeduplicateTokens[multihistory, 4, 7]] & @@@ {
          {7, 4}, {MultihistoryToken[4], MultihistoryToken[7]}, {{{4, 7}}}, {{{7, 4, 7}, {}}}},
        VerificationTest[DeduplicateTokens[4, 7] @ multihistory, DeduplicateTokens[multihistory, 4, 7]],
        VerificationTest[DeduplicateTokens[{{4, 7}}] @ multihistory, DeduplicateTokens[multihistory, 4, 7]],
        VerificationTest[DeduplicateTokens[multihistory, ##], multihistory] & @@@ {{4, 4}, {{}}, {{{4}, {7}}}},
        VerificationTest[
          DeduplicateTokens[multihistory, 4, 7, "AllGenerations" -> #], DeduplicateTokens[multihistory, 4, 7]] & /@
            {True, False},
        VerificationTest[
          DeduplicateTokens[4, 7, "AllGenerations" -> False] @ multihistory, DeduplicateTokens[multihistory, 4, 7]],
        VerificationTest[
          DeduplicateTokens[multihistory, {{4, 7}}, "AllGenerations" -> False], DeduplicateTokens[multihistory, 4, 7]],
        VerificationTest[DeduplicateTokens[multihistory, {}, "AllGenerations" -> False], multihistory],

        VerificationTest[
          DeduplicateTokens[multihistory, {{4, 7}, {1, 3}, {2, 6}}],
          DeduplicateTokens[DeduplicateTokens[DeduplicateTokens[multihistory, 4, 7], 2, 6], 1, 3]],
        VerificationTest[tokenCount @ DeduplicateTokens[multihistory, {{4, 7}, {1, 3}, {2, 6}}], 17],

        VerificationTest[
          Unfold[DeduplicateTokens[multihistory, #]], multihistory] & /@ {{{4, 7}}, {{1, 3}}, {{4, 7}, {1, 3}, {2, 6}}},
        VerificationTest[
          Unfold[DeduplicateTokens[multihistory, {{4, 7}, {1, 3}, {2, 6}}], 1],
          generate[binaryTreeRule, {{1, 2}, {1, 3}}, 1]],

        (* Properties and conversions of folded multihistories *)

        VerificationTest[
          {VertexCount[#], EdgeCount[#]} & @ TokenEventGraph @ DeduplicateTokens[multihistory, 4, 7], {25, 30}],
        With[{folded = DeduplicateTokens[multihistory, 4, 7]},
          testUnevaluated[
            SetReplaceTypeConvert[WolframModelEvolutionObject] @ folded,
            {SetReplaceTypeConvert::foldedHypergraphMultihistory}]
        ],
        VerificationTest[
          SetReplaceTypeConvert[WolframModelEvolutionObject] @ Unfold @ DeduplicateTokens[multihistory, 4, 7],
          SetReplaceTypeConvert[WolframModelEvolutionObject] @ multihistory],

        (* Invalid merges *)

        (* The initial state would be different. *)
        testUnevaluated[DeduplicateTokens[multihistory, ##], {DeduplicateTokens::mergedInitialVertices}] & @@@
          {{1, 2}, {3, 6}, {1, 5}, {{{4, 7}, {1, 2}}}},
        (* Tokens {1, 4} and {3, 4} are created together, and the vertex 3 of the initial state becomes 1. *)
        testUnevaluated[DeduplicateTokens[multihistory, 4, 5], {DeduplicateTokens::mergedInitialVertices}]
      }],

      (* A token becomes its own descendant, and the unfolding of the loop is checked up to the generation of the
         multihistory. *)
      With[{multihistory = generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 3]}, {
        VerificationTest[
          historyLists @ DeduplicateTokens[multihistory, {{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}],
          <|"TerminationReason" -> "Complete",
            "Expressions" -> {{1, 2}, {2, 3}, {3, 1}},
            "EventRuleIndices" -> {0, 1, 1, 1},
            "EventInputs" -> {{}, {1, 2}, {3, 1}, {2, 3}},
            "EventOutputs" -> {{1, 2, 3}, {1, 2}, {3, 1}, {2, 3}},
            "EventGenerations" -> {0, 1, 1, 1},
            "MaxGeneration" -> 3,
            "MaxDestroyerEvents" -> Infinity|>],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, {{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}]], multihistory],
        (* No matches are left in this multihistory, so it can be unfolded to any generation. *)
        VerificationTest[
          Unfold[DeduplicateTokens[multihistory, {{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}], 4],
          generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 4]],
        With[{folded = DeduplicateTokens[multihistory, {{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}], infinity = Infinity},
          testUnevaluated[Unfold[folded, infinity], {Unfold::infiniteUnfolding}]
        ],
        (* It cannot if only some of the tokens are merged. *)
        With[{folded = DeduplicateTokens[multihistory, 1, 4]},
          testUnevaluated[Unfold[folded, 4], {Unfold::notGeneratedGeneration}]
        ],
        VerificationTest[
          Unfold[DeduplicateTokens[multihistory, {{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}], 2],
          generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 2]],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 4]], multihistory]
      }],

      (* Every event creates a new vertex, and the hyperedges {2, 2}, {3, 3}, ... exist at the same time. *)
      With[{multihistory = generate[newVertexRule, {{1}}, 4]}, {
        testUnevaluated[
            DeduplicateTokens[multihistory, ##], {DeduplicateTokens::coexistingMergedVertices}] & @@@
          {{3, 5}, {1, 2}, {2, 4}, {5, 7}},
        (* The last token {1} is not yet used, so it cannot be distinguished from the previous one up to the generation
           of the multihistory. *)
        testUnevaluated[DeduplicateTokens[multihistory, 6, 8], {DeduplicateTokens::notShownForAllGenerations}],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, 6, 8, "AllGenerations" -> False]], multihistory]
      }],
      With[{multihistory = generate[newVertexRule, {{1}}, 5]},
        testUnevaluated[DeduplicateTokens[multihistory, 6, 8], {DeduplicateTokens::coexistingMergedVertices}]
      ],

      (* An instance of {1, 2} made by one event and an instance of {2, 1} made by another one do not match the rule,
         because their vertices 2 are different. *)
      With[{multihistory = generate[pairRules, {{1}, {1}}, 2]},
        testUnevaluated[DeduplicateTokens[multihistory, ##], {DeduplicateTokens::unmatchedUnfoldedEvent}] & @@@
          {{3, 5}, {{{3, 5}, {4, 6}}}}
      ],

      With[{multihistory = generate[{{1, 2}} -> {{1, 2, 2}}, {{1, 2}}, 1]},
        testUnevaluated[DeduplicateTokens[multihistory, 1, 2], {DeduplicateTokens::differentHyperedgeLengths}]
      ],

      (* The hyperedge {1, 3} is not what the rule creates. *)
      With[{
          multihistory = hypergraphHistory[
            {{{1, 2}} -> {{1, 2}}}, 1, Infinity, "Complete", {{1, 2}, {1, 3}}, {0, 1}, {{}, {1}}, {{1}, {2}}, {0, 1}]},
        testUnevaluated[DeduplicateTokens[multihistory, 1, 1], {DeduplicateTokens::inconsistentVertexNames}]
      ],

      (** Validity for all generations **)

      (* The first event keeps the hyperedge {1, 2}, and its copy is merged with it. The events that use the copy are
         needed to check that, and the first multihistory does not have them. *)
      With[{multihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, 1]}, {
        testUnevaluated[DeduplicateTokens[multihistory, ##], {DeduplicateTokens::notShownForAllGenerations}] & @@@
          {{1, 3}, {2, 6}, {{{4, 7}, {1, 3}}}},
        VerificationTest[
          Unfold[DeduplicateTokens[multihistory, ##, "AllGenerations" -> False]], multihistory] & @@@
            {{1, 3}, {2, 6}, {{{4, 7}, {1, 3}}}},
        (* Tokens {1, 4} and {1, 5} are made by events that cannot both happen, so no event uses both of them. *)
        VerificationTest[Unfold[DeduplicateTokens[multihistory, 4, 7]], multihistory]
      }],
      With[{multihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2]},
        VerificationTest[Unfold[DeduplicateTokens[multihistory, ##]], multihistory] & @@@
          {{1, 3}, {2, 6}, {{{4, 7}, {1, 3}}}}
      ],

      (* It is not known what the events that are not in the multihistory do. *)
      Function[{multihistory}, {
        testUnevaluated[DeduplicateTokens[multihistory, 1, 3], {DeduplicateTokens::notShownForAllGenerations}],
        VerificationTest[Head[DeduplicateTokens[multihistory, 1, 3, "AllGenerations" -> False]], Multihistory]
      }] /@ {
        GenerateSingleHistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxGeneration -> 2] @ {{1, 2}, {1, 3}},
        GenerateMultihistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxEvents -> 4] @ {{1, 2}, {1, 3}}},

      (* This deduplication makes a loop and leaves matches that are not events. It is valid, because it merges less
         than the deduplication of all tokens of the cycle, after which no matches are left. *)
      With[{multihistory = generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 3]}, {
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, {{2, 5}, {1, 4, 7}}]], False],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, {{2, 5}, {1, 4, 7}}]], multihistory]
      }],

      (* {1, 1} is replaced with itself, and merging it with its copy merges all events that do that. Such a loop is
         only shown to be valid if no matches are left, which requires {2, 2} to be merged with its copy as well. The
         tokens to merge for that are found even though they are of the later generations. *)
      With[{multihistory = generate[{{1, 3}} -> {{3, 3}}, {{1, 1}, {1, 2}}, 2]}, {
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, 1, 3]], False],
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, {{1, 3}, {4, 6}}]]],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 3]], multihistory]
      }],

      (* Here, {1, 1} is replaced with itself as well, and merging it with its copy is valid. But the other rule makes
         new vertices that exist at the same time forever, so matches are always left, and it is not shown. *)
      With[{multihistory = generate[{{{1, 1}} -> {{1, 1}}, {{1}} -> {{1}, {2, 2}}}, {{1, 1}, {2}}, 3]}, {
        testUnevaluated[DeduplicateTokens[multihistory, 1, 3], {DeduplicateTokens::notShownForAllGenerations}],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 3, "AllGenerations" -> False]], multihistory]
      }],

      (* Every valid merge of a pair of tokens yields a multihistory that unfolds to the original one. *)
      Function[{rules, init, generation},
        With[{multihistory = generate[rules, init, generation]},
          VerificationTest[
            Unfold /@ Select[
              Quiet[
                DeduplicateTokens[multihistory, ##, "AllGenerations" -> False] & @@@
                  Subsets[Range[tokenCount[multihistory]], {2}]],
              Head[#] === Multihistory &],
            {multihistory..},
            SameTest -> MatchQ]
        ]
      ] @@@ {
        {binaryTreeRule, {{1, 2}, {1, 3}}, 2},
        {cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 2},
        {{{{1, 2}} -> {{1, 3}, {3, 2}}, {{1, 2}, {2, 3}} -> {{1, 3}}}, {{1, 1}, {1, 1}}, 2}}
    }]
  |>
|>
