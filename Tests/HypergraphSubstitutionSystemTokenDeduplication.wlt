<|
  "HypergraphSubstitutionSystemTokenDeduplication" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      historyLists[Multihistory[_, data_]] := Normal /@ KeyDrop[data, "Rules"];
      eventLists[multihistory_] := KeyTake[
        historyLists[multihistory],
        {"Expressions", "EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations"}];

      generate[rules_, init_, parameters___] :=
        GenerateMultihistory[HypergraphSubstitutionSystem[rules], parameters][init];
      generateDeduplicated[rules_, init_, parameters___] :=
        generate[rules, init, TokenDeduplication -> "SameContext", parameters];
      generateAlternatives[rules_, init_, parameters___] :=
        generate[rules, init, TokenDeduplication -> "Alternatives", parameters];

      $triangleRule = {{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}};
      $triangle = {{1, 2}, {2, 3}, {3, 1}};
      $twoStepRules = {{{1, 2}, {2, 3}} -> {{1, 3, 3}}, {{1, 3, 3}} -> {{1, 4}, {4, 3}}};
      $shortcutRule = {{1, 2}, {2, 3}} -> {{1, 3}};
      (* Two branches of three events each make {1, 3} and {3, 2} from {1, 2}. *)
      $branchRules = {
        {{1, 2}} -> {{1, 3, 3}, {3, 2, 2}}, {{1, 2}} -> {{1, 3, 3, 3}, {3, 2, 2, 2}},
        {{1, 2, 2}} -> {{1, 2}}, {{1, 2, 2, 2}} -> {{1, 2}}};
      (* Two events mark the hyperedges, and one event removes both marks. *)
      $splitLoopRules = {{{1, 2}} -> {{1, 2, 2}}, {{1, 2, 2}, {2, 3, 3}} -> {{1, 2}, {2, 3}}};
      (* A hyperedge is split in two marked halves in one of two ways, the marks are removed, and one event joins the
         halves. *)
      $joinLoopRules = {
        {{1, 2}} -> {{1, 3, 3}, {3, 2, 2}}, {{1, 2}} -> {{1, 3, 3, 3}, {3, 2, 2, 2}},
        {{1, 2, 2}} -> {{1, 2, 1, 2}}, {{1, 2, 2, 2}} -> {{1, 2, 1, 2}},
        {{1, 2, 1, 2}, {2, 3, 2, 3}} -> {{1, 3}}};

      (* {rules, init, generation, tokens without deduplication, with "SameContext", with "Alternatives"} *)
      $systems = {
        (* The outputs of an event are its inputs with a vertex that no other hyperedge has replaced. *)
        {$triangleRule, $triangle, 4, 243, 3, 3},
        (* {2, 5} keeps vertex 2 of the first event, and {1, 2} that of the second one. *)
        {$triangleRule, {{1, 2}, {2, 3}, {2, 5}}, 4, 19, 7, 6},
        (* The state is the same again after two events. *)
        {$twoStepRules, $triangle, 6, 120, 6, 6},
        {{{{1, 2}} -> {{1, 2, 2}}, {{1, 2, 2}} -> {{1, 2}}}, {{1, 2}}, 6, 7, 2, 2},
        (* The same hyperedge is made by different sequences of events that use the same hyperedges. *)
        {$shortcutRule, Partition[Range[6], 2, 1], 6, 39, 15, 15},
        (* Both matches to the same two hyperedges make the same state. *)
        {{{1, 2}, {1, 3}} -> {{1, 2}, {1, 3}, {2, 4}, {3, 4}}, {{1, 2}, {1, 3}}, 3, 122, 22, 22},
        {{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {2, 4}, {3, 4}}, {{1, 1}, {1, 1}}, 3, 3082, 918, 62},
        (* Different rules make the same hyperedge. *)
        {{{{1, 2}} -> {{2, 1}}, {{1, 2}} -> {{2, 1}, {1}}, {{1, 2}, {1}} -> {{1, 2}}}, {{1, 2}}, 4, 58, 36, 12},
        (* Events with different inputs make hyperedges with the same contents. *)
        {{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}}, {{1, 2}, {1, 3}}, 5, 188, 188, 47},
        {{{1, 2}, {3, 2}} -> {{1, 3}, {2, 3}, {4, 3}}, {{1, 2}, {3, 2}}, 4, 1988, 1988, 85},
        {{{{1, 2}} -> {{1, 3}, {2, 3}}, {{1, 2}} -> {{1, 3}, {2, 4}}}, {{1, 2}}, 2, 21, 21, 12},
        (* Branches that end with two events. *)
        {$branchRules, {{1, 2}}, 6, 169, 169, 43},
        (* The last two rules match a hyperedge of both branches with a hyperedge of one of them. *)
        {Join[$branchRules, {{{1, 2}, {2, 3, 3, 3}} -> {{1}}, {{1, 2}, {2, 3, 3}} -> {{3}}}], {{1, 2}}, 4, 47, 47, 23},
        (* The state is the same again after three events, the first two of which do not depend on each other. *)
        {$splitLoopRules, {{1, 2}, {2, 3}}, 6, 14, 8, 4},
        (* The halves of a hyperedge are made in two ways, so each has two creators, and are joined again. *)
        {$joinLoopRules, {{1, 2}}, 6, 31, 9, 7},
        (* A hyperedge made by two events that are never in one history is reversed. *)
        {{{{1, 1, 1}} -> {{1, 1}}, {{1, 2}} -> {{2, 1}}, {{1, 2}, {1, 2}, {2, 1}} -> {{2, 2, 2}, {1, 1}}},
         {{4, 4, 4}, {3, 4}, {3, 4}, {4, 3}}, 4, 324, 14, 13},
        (* Nothing is deduplicated. *)
        {{{1}} -> {{1}, {2, 2}}, {{1}}, 4, 9, 9, 9},
        {{{}} -> {{}, {1}}, {{}}, 3, 7, 7, 7}};
    ),
    "tests" -> With[{
        triangleRule = $triangleRule, triangle = $triangle, twoStepRules = $twoStepRules,
        shortcutRule = $shortcutRule, branchRules = $branchRules, splitLoopRules = $splitLoopRules,
        joinLoopRules = $joinLoopRules,
        systems = $systems}, {
      (* Symbol Leak *)
      testSymbolLeak[generateDeduplicated[twoStepRules, triangle, MaxGeneration -> 6]],
      testSymbolLeak[generateAlternatives[branchRules, {{1, 2}}, MaxGeneration -> 4]],

      (* Parameters *)
      VerificationTest[
        SetReplaceSystemParameters[HypergraphSubstitutionSystem],
        {MaxGeneration, MaxDestroyerEvents, MaxEvents, TokenDeduplication}],

      testUnevaluated[
        GenerateMultihistory[HypergraphSubstitutionSystem[triangleRule], TokenDeduplication -> #][triangle],
        {GenerateMultihistory::invalidParameter}] & /@ {"Any", All, True},

      Function[{tokenDeduplication}, {
        testUnevaluated[
          GenerateMultihistory[
            HypergraphSubstitutionSystem[triangleRule], TokenDeduplication -> tokenDeduplication,
            MaxDestroyerEvents -> 2][
            triangle],
          {GenerateMultihistory::tokenDeduplicationNotMultiway}],

        testUnevaluated[
          GenerateSingleHistory[HypergraphSubstitutionSystem[triangleRule], TokenDeduplication -> tokenDeduplication][
            triangle],
          {GenerateSingleHistory::tokenDeduplicationNotMultiway}]
      }] /@ {"SameContext", "Alternatives"},

      (* None is the default. *)
      VerificationTest[
        generate[triangleRule, triangle, MaxGeneration -> 3, TokenDeduplication -> None],
        generate[triangleRule, triangle, MaxGeneration -> 3]],

      (* The history *)
      VerificationTest[
        historyLists[generateDeduplicated[triangleRule, triangle, MaxGeneration -> 4]],
        <|"TerminationReason" -> "Complete",
          "Expressions" -> triangle,
          "EventRuleIndices" -> {0, 1, 1, 1},
          "EventInputs" -> {{}, {1, 2}, {3, 1}, {2, 3}},
          "EventOutputs" -> {{1, 2, 3}, {1, 2}, {3, 1}, {2, 3}},
          "EventGenerations" -> {0, 1, 1, 1},
          "MaxGeneration" -> 4,
          "MaxDestroyerEvents" -> Infinity|>],

      (* Existing tokens are in the order of the outputs. *)
      VerificationTest[
        KeyTake[
          historyLists[
            generateDeduplicated[{{1, 2}, {2, 3}} -> {{4, 3}, {1, 4}}, triangle, MaxGeneration -> 2]],
          {"Expressions", "EventInputs", "EventOutputs"}],
        <|"Expressions" -> triangle,
          "EventInputs" -> {{}, {1, 2}, {3, 1}, {2, 3}},
          "EventOutputs" -> {{1, 2, 3}, {2, 1}, {1, 3}, {3, 2}}|>],

      (* The second event of a path of three hyperedges makes {1, 4} either way, and only once. *)
      VerificationTest[
        KeyTake[
          historyLists[generateDeduplicated[shortcutRule, Partition[Range[4], 2, 1]]],
          {"Expressions", "EventInputs", "EventOutputs", "EventGenerations", "MaxGeneration"}],
        <|"Expressions" -> {{1, 2}, {2, 3}, {3, 4}, {1, 3}, {2, 4}, {1, 4}},
          "EventInputs" -> {{}, {1, 2}, {2, 3}, {4, 3}, {1, 5}},
          "EventOutputs" -> {{1, 2, 3}, {4}, {5}, {6}, {6}},
          "EventGenerations" -> {0, 1, 1, 2, 2},
          "MaxGeneration" -> 3|>],

      (* Without MaxGeneration, the history of a system with loops is finite, and it has all generations. *)
      VerificationTest[
        Last[generateDeduplicated[triangleRule, triangle]] /@ {"TerminationReason", "MaxGeneration"},
        {"Complete", 2}],

      VerificationTest[AllGenerationsQ[generateDeduplicated[#1, triangle]]] & /@ {triangleRule, twoStepRules},

      VerificationTest[
        eventLists[Unfold[generateDeduplicated[triangleRule, triangle], 5]],
        eventLists[generate[triangleRule, triangle, MaxGeneration -> 5]]],

      (* MaxEvents counts the events of the history with deduplicated tokens. *)
      VerificationTest[
        Last[generateDeduplicated[triangleRule, triangle, MaxEvents -> 2]] /@
          {"TerminationReason", "EventInputs"} // Map[Normal],
        {"MaxEvents", {{}, {1, 2}, {3, 1}}}],

      (* "Alternatives": the hyperedges that the two branches make are the same ones, each with two creators, and the
         vertex that the second branch creates gets the name of the vertex of the first one. *)
      VerificationTest[
        historyLists[generateAlternatives[branchRules, {{1, 2}}, MaxGeneration -> 2]],
        <|"TerminationReason" -> "Complete",
          "Expressions" -> {{1, 2}, {1, 3, 3}, {3, 2, 2}, {1, 3, 3, 3}, {3, 2, 2, 2}, {1, 3}, {3, 2}},
          "EventRuleIndices" -> {0, 1, 2, 3, 3, 4, 4},
          "EventInputs" -> {{}, {1}, {1}, {2}, {3}, {4}, {5}},
          "EventOutputs" -> {{1}, {2, 3}, {4, 5}, {6}, {7}, {6}, {7}},
          "EventGenerations" -> {0, 1, 1, 2, 2, 2, 2},
          "MaxGeneration" -> 2,
          "MaxDestroyerEvents" -> Infinity|>],

      (* The history has as many hyperedges as a single history, instead of four times more every two generations. *)
      VerificationTest[
        Length[Normal[Last[generateAlternatives[branchRules, {{1, 2}}, MaxGeneration -> #]]["Expressions"]]] & /@
          Range[8],
        {5, 7, 15, 19, 35, 43, 75, 91}],

      (* "Alternatives": the event that removes both marks returns the state before two other events. *)
      VerificationTest[
        KeyTake[
          historyLists[generateAlternatives[splitLoopRules, {{1, 2}, {2, 3}}]],
          {"TerminationReason", "Expressions", "EventInputs", "EventOutputs", "MaxGeneration"}],
        <|"TerminationReason" -> "Complete",
          "Expressions" -> {{1, 2}, {2, 3}, {1, 2, 2}, {2, 3, 3}},
          "EventInputs" -> {{}, {1}, {2}, {3, 4}},
          "EventOutputs" -> {{1, 2}, {3}, {4}, {1, 2}},
          "MaxGeneration" -> 3|>],

      VerificationTest[AllGenerationsQ[generateAlternatives[splitLoopRules, {{1, 2}, {2, 3}}]]],

      (* "Alternatives": the halves have two creators each, and the event that joins them returns the first hyperedge
         whichever of them made the halves. *)
      VerificationTest[
        KeyTake[
          historyLists[generateAlternatives[joinLoopRules, {{1, 2}}]],
          {"TerminationReason", "Expressions", "EventInputs", "EventOutputs", "MaxGeneration"}],
        <|"TerminationReason" -> "Complete",
          "Expressions" ->
            {{1, 2}, {1, 3, 3}, {3, 2, 2}, {1, 3, 3, 3}, {3, 2, 2, 2}, {1, 3, 1, 3}, {3, 2, 3, 2}},
          "EventInputs" -> {{}, {1}, {1}, {2}, {3}, {4}, {5}, {6, 7}},
          "EventOutputs" -> {{1}, {2, 3}, {4, 5}, {6}, {7}, {6}, {7}, {1}},
          "MaxGeneration" -> 4|>],

      VerificationTest[AllGenerationsQ[generateAlternatives[joinLoopRules, {{1, 2}}]]],

      (* Unfolding gives the history without deduplication, with the same indices. *)
      Function[{rules, init, generation, tokenCount, deduplicatedTokenCount, alternativesTokenCount}, With[{
          multihistory = generate[rules, init, MaxGeneration -> generation],
          deduplicatedMultihistory = generateDeduplicated[rules, init, MaxGeneration -> generation],
          alternativesMultihistory = generateAlternatives[rules, init, MaxGeneration -> generation]}, {
        VerificationTest[
          Length[Normal[Last[#]["Expressions"]]] & /@
            {multihistory, deduplicatedMultihistory, alternativesMultihistory},
          {tokenCount, deduplicatedTokenCount, alternativesTokenCount}],
        VerificationTest[
          eventLists[Unfold[deduplicatedMultihistory, generation]], eventLists[multihistory]],
        VerificationTest[
          eventLists[Unfold[alternativesMultihistory, generation]], eventLists[multihistory]]
      }]] @@@ systems
    }]
  |>
|>
