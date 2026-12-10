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

      (* Vertices of the unfolding *)

      (* The event of the folded cycle has inputs {1, 2}, {2, 3} and outputs {1, 2}, {2, 3}: the vertex that it
         creates has the name of the vertex that it replaces. A rule that keeps that vertex has the same folded
         multihistory, so the rules say which vertices are new. *)
      With[{
          init = {{1, 2}, {2, 3}, {3, 1}},
          keepingRule = {{1, 2}, {2, 3}} -> {{1, 2}, {2, 3}},
          generateFolded =
            GenerateMultihistory[HypergraphSubstitutionSystem[#], TokenDeduplication -> "SameContext"] &}, {
        VerificationTest[
          historyLists[generateFolded[cycleRule] @ init], historyLists[generateFolded[keepingRule] @ init]],
        VerificationTest[
          Normal[Last[generateFolded[cycleRule] @ init]["Expressions"]], {{1, 2}, {2, 3}, {3, 1}}],
        VerificationTest[Unfold[generateFolded[cycleRule] @ init, 2], generate[cycleRule, init, 2]],
        VerificationTest[Unfold[generateFolded[keepingRule] @ init, 2], generate[keepingRule, init, 2]],
        VerificationTest[
          Normal[Last[Unfold[generateFolded[cycleRule] @ init, 1]]["Expressions"]],
          {{1, 2}, {2, 3}, {3, 1}, {1, 4}, {4, 3}, {3, 5}, {5, 2}, {2, 6}, {6, 1}}],
        (* The vertices keep their names, and everything else is the same. *)
        VerificationTest[
          Normal[Last[Unfold[generateFolded[cycleRule] @ init, 1, "UniqueVertices" -> False]]["Expressions"]],
          {{1, 2}, {2, 3}, {3, 1}, {1, 2}, {2, 3}, {3, 1}, {1, 2}, {2, 3}, {3, 1}}],
        VerificationTest[
          KeyDrop[historyLists[Unfold[generateFolded[cycleRule] @ init, 2, "UniqueVertices" -> False]], "Expressions"],
          KeyDrop[historyLists[generate[cycleRule, init, 2]], "Expressions"]],
        VerificationTest[
          Unfold[generateFolded[cycleRule] @ init, 2, "UniqueVertices" -> False],
          Unfold[generateFolded[keepingRule] @ init, 2, "UniqueVertices" -> False],
          SameTest -> (historyLists[#1] === historyLists[#2] &)],
        VerificationTest[
          Unfold[2, "UniqueVertices" -> False] @ generateFolded[cycleRule] @ init,
          Unfold[generateFolded[cycleRule] @ init, 2, "UniqueVertices" -> False]],
        VerificationTest[
          Unfold["UniqueVertices" -> True] @ generate[cycleRule, init, 2], generate[cycleRule, init, 2]],
        (* The names that are kept and the rules are enough for the unique names. *)
        VerificationTest[
          Unfold[Unfold[generateFolded[#] @ init, 2, "UniqueVertices" -> False]], generate[#, init, 2]] & /@
            {cycleRule, keepingRule}
      }],

      (* Without a loop: the new vertex of the second rule gets the name of the vertex 4 that the first rule keeps. *)
      With[{
          rules = {{{4, 3, 3}} -> {{3, 4}}, {{4, 3, 3}} -> {{3, 1}}},
          folded = GenerateMultihistory[
            HypergraphSubstitutionSystem[{{{4, 3, 3}} -> {{3, 4}}, {{4, 3, 3}} -> {{3, 1}}}],
            TokenDeduplication -> "SameContext"] @ {{4, 3, 3}}}, {
        VerificationTest[Normal[Last[folded]["Expressions"]], {{4, 3, 3}, {3, 4}}],
        VerificationTest[Unfold[folded], generate[rules, {{4, 3, 3}}, 2]],
        VerificationTest[Normal[Last[Unfold[folded]]["Expressions"]], {{4, 3, 3}, {3, 4}, {3, 5}}],
        VerificationTest[
          Normal[Last[Unfold[folded, "UniqueVertices" -> False]]["Expressions"]], {{4, 3, 3}, {3, 4}, {3, 4}}],
        VerificationTest[Unfold[Unfold[folded, "UniqueVertices" -> False]], generate[rules, {{4, 3, 3}}, 2]]
      }],

      (* A generated multihistory has no vertices to rename. *)
      Function[{rules, init, generation},
        With[{multihistory = generate[rules, init, generation]},
          VerificationTest[Unfold[multihistory, "UniqueVertices" -> False], multihistory]
        ]
      ] @@@ systems,

      (* The rules are not used if the vertices keep their names. *)
      With[{multihistory = DeduplicateTokens[generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2], 4, 7]},
        VerificationTest[
          historyLists[Unfold[
            Multihistory[First[multihistory], Append[Last[multihistory], "Rules" -> {}]], "UniqueVertices" -> False]],
          historyLists[Unfold[multihistory, "UniqueVertices" -> False]]]
      ],

      (* A vertex that the rule keeps has to be a vertex of the inputs, which 3 is not, and the outputs have to have
         as many vertices as the outputs of the rule. The names are not checked if they are kept. *)
      Function[{hyperedge},
        With[{
            multihistory = hypergraphHistory[
              {{{1, 2}} -> {{1, 2}}},
              1,
              Infinity,
              "Complete",
              {{1, 2}, hyperedge},
              {0, 1},
              {{}, {1}},
              {{1}, {2}},
              {0, 1}]}, {
          testUnevaluated[Unfold[multihistory], {Unfold::inconsistentUnfoldedEvent}],
          VerificationTest[Unfold[multihistory, "UniqueVertices" -> False], multihistory]
        }]
      ] /@ {{1, 3}, {1}},

      With[{multihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, 2]}, {
        testUnevaluated[
          Unfold[multihistory, "UniqueVertices" -> #], {Unfold::invalidUniqueVertices}] & /@ {1, "x", Automatic},
        testUnevaluated[Unfold[multihistory, 1, "UniqueVertices" -> 1], {Unfold::invalidUniqueVertices}],
        testUnevaluated[Unfold[multihistory, "x" -> 1], {Unfold::optx}],
        testUnevaluated[Unfold[multihistory, 1, 2, "UniqueVertices" -> False], {Unfold::unexpectedArguments}]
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
        (* The last token {1} is not yet used, so merging it with the previous one is valid up to the generation of
           the multihistory. The next event is then merged with the last one, and creates another vertex 5 while
           {5, 5} still exists. *)
        testUnevaluated[DeduplicateTokens[multihistory, 6, 8], {DeduplicateTokens::notValidForAllGenerations}],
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
         not in the first multihistory, and the merge is still found to be valid for all generations. *)
      Function[{generation},
        With[{multihistory = generate[binaryTreeRule, {{1, 2}, {1, 3}}, generation]},
          VerificationTest[Unfold[DeduplicateTokens[multihistory, ##]], multihistory] & @@@
            {{1, 3}, {2, 6}, {4, 7}, {{{4, 7}, {1, 3}}}}
        ]
      ] /@ {1, 2, 3},

      (* It is not known what the events that are not in the multihistory do. *)
      Function[{multihistory}, {
        testUnevaluated[DeduplicateTokens[multihistory, 1, 3], {DeduplicateTokens::notCheckedForAllGenerations}],
        VerificationTest[Head[DeduplicateTokens[multihistory, 1, 3, "AllGenerations" -> False]], Multihistory]
      }] /@ {
        GenerateSingleHistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxGeneration -> 2] @ {{1, 2}, {1, 3}},
        GenerateMultihistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxEvents -> 4] @ {{1, 2}, {1, 3}}},

      (* This deduplication makes a loop and leaves matches that are not events, so the multihistory does not describe
         all generations, but the deduplication is valid for all of them. *)
      With[{multihistory = generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 3]}, {
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, {{2, 5}, {1, 4, 7}}]], False],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, {{2, 5}, {1, 4, 7}}]], multihistory]
      }],

      (* {1, 1} is replaced with itself, and merging it with its copy merges all events that do that. The rule creates
         no vertices, so every deduplication that is valid up to the generation of the multihistory is valid for all
         generations. *)
      With[{multihistory = generate[{{1, 3}} -> {{3, 3}}, {{1, 1}, {1, 2}}, 2]}, {
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, 1, 3]], False],
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, {{1, 3}, {4, 6}}]]],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 3]], multihistory]
      }],

      (* Here, {1, 1} is replaced with itself as well, and the other rule makes new vertices that exist at the same
         time forever, so matches are always left. The loop does not use these vertices, so merging {1, 1} with its
         copy is valid for all generations. *)
      Function[{generation},
        With[{multihistory = generate[{{{1, 1}} -> {{1, 1}}, {{1}} -> {{1}, {2, 2}}}, {{1, 1}, {2}}, generation]},
          VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 3]], multihistory]
        ]
      ] /@ {1, 3, 6},

      (* The two initial hyperedges are the same, and merging them merges the events that replace them, which create
         different vertices. The first multihistory has no events yet. *)
      With[{
          multihistory = generate[{{1, 2}} -> {{1, 3}}, {{1, 1}, {1, 1}}, 0],
          laterMultihistory = generate[{{1, 2}} -> {{1, 3}}, {{1, 1}, {1, 1}}, 1]}, {
        testUnevaluated[DeduplicateTokens[multihistory, 1, 2], {DeduplicateTokens::notValidForAllGenerations}],
        VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 2, "AllGenerations" -> False]], multihistory],
        testUnevaluated[DeduplicateTokens[laterMultihistory, 1, 2], {DeduplicateTokens::coexistingMergedVertices}]
      }],

      (* A deduplication can stop being valid any number of generations later. Here, the merged hyperedges are
         replaced with longer ones three times before the vertices are created. *)
      With[{
          rules = {
            {{1, 1}} -> {{1, 1, 1}}, {{1, 1, 1}} -> {{1, 1, 1, 1}}, {{1, 1, 1, 1}} -> {{1, 1, 1, 1, 1}},
            {{1, 1, 1, 1, 1}} -> {{2}}},
          init = {{1, 1}, {1, 1}}}, {
        Function[{generation}, With[{multihistory = generate[rules, init, generation]}, {
          testUnevaluated[DeduplicateTokens[multihistory, 1, 2], {DeduplicateTokens::notValidForAllGenerations}],
          VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 2, "AllGenerations" -> False]], multihistory]
        }]] /@ {0, 1, 2, 3},
        With[{multihistory = generate[rules, init, 4]},
          testUnevaluated[DeduplicateTokens[multihistory, 1, 2], {DeduplicateTokens::coexistingMergedVertices}]
        ],
        (* Without the last rule, no vertices are created. *)
        With[{multihistory = generate[Most[rules], init, #]},
          VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 2]], multihistory]
        ] & /@ {0, 4}
      }],

      (* The merged loop makes a hyperedge {1, 1, 1} every time, so there can be any number of them at the same time,
         and two of them are replaced with a new vertex. Two events that do that can happen in the same history
         starting from generation 5. *)
      With[{
          rules = {{{1, 1}} -> {{1, 1}, {1, 1, 1}}, {{1, 1, 1}, {1, 1, 1}} -> {{2, 2, 2, 2}}}, init = {{1, 1}}}, {
        Function[{generation}, With[{multihistory = generate[rules, init, generation]}, {
          testUnevaluated[DeduplicateTokens[multihistory, 1, 2], {DeduplicateTokens::notValidForAllGenerations}],
          VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 2, "AllGenerations" -> False]], multihistory]
        }]] /@ {1, 4},
        With[{multihistory = generate[rules, init, 5]},
          testUnevaluated[DeduplicateTokens[multihistory, 1, 2], {DeduplicateTokens::coexistingMergedVertices}]
        ]
      }],

      (* The first of these deduplications stays valid up to generation 4, where the multihistory has 1,691 tokens,
         and the second one up to generation 3. That they are not valid later is found from the 5 tokens of
         generation 1. *)
      With[{multihistory = generate[{{3, 1}, {2, 3}} -> {{2, 3}, {3, 2}, {3, 4}}, {{1, 1}, {1, 2}}, 1]}, {
        testUnevaluated[
          DeduplicateTokens[multihistory, #], {DeduplicateTokens::notValidForAllGenerations}] & /@
            {{{1, 3}, {2, 5}}, {{1, 3, 4}, {2, 5}}},
        VerificationTest[
          Unfold[DeduplicateTokens[multihistory, #, "AllGenerations" -> False]], multihistory] & /@
            {{{1, 3}, {2, 5}}, {{1, 3, 4}, {2, 5}}},
        VerificationTest[Unfold[DeduplicateTokens[multihistory, #]], multihistory] & /@
          {{{1, 3, 4}}, {{2, 5}, {3, 4}}}
      }],

      (* The check for all generations is a search, which is limited by the number of its states. *)
      With[{multihistory = generate[{{{1, 1}} -> {{1, 1}}, {{1}} -> {{1}, {2, 2}}}, {{1, 1}, {2}}, 3]},
        Block[{SetReplace`PackageScope`$deduplicationMaxStateCount = 0}, {
          testUnevaluated[DeduplicateTokens[multihistory, 1, 3], {DeduplicateTokens::notCheckedForAllGenerations}],
          VerificationTest[Unfold[DeduplicateTokens[multihistory, 1, 3, "AllGenerations" -> False]], multihistory]
        }]
      ],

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
