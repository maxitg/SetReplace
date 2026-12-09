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

      $triangleRule = {{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}};
      $triangle = {{1, 2}, {2, 3}, {3, 1}};
      $twoStepRules = {{{1, 2}, {2, 3}} -> {{1, 3, 3}}, {{1, 3, 3}} -> {{1, 4}, {4, 3}}};
      $shortcutRule = {{1, 2}, {2, 3}} -> {{1, 3}};

      (* {rules, init, generation, tokens without deduplication, tokens with deduplication} *)
      $systems = {
        (* The outputs of an event are its inputs with a vertex that no other hyperedge has replaced. *)
        {$triangleRule, $triangle, 4, 243, 3},
        (* {2, 5} keeps vertex 2 of the first event, and {1, 2} that of the second one. *)
        {$triangleRule, {{1, 2}, {2, 3}, {2, 5}}, 4, 19, 7},
        (* The state is the same again after two events. *)
        {$twoStepRules, $triangle, 6, 120, 6},
        {{{{1, 2}} -> {{1, 2, 2}}, {{1, 2, 2}} -> {{1, 2}}}, {{1, 2}}, 6, 7, 2},
        (* The same hyperedge is made by different sequences of events that use the same hyperedges. *)
        {$shortcutRule, Partition[Range[6], 2, 1], 6, 39, 15},
        (* Both matches to the same two hyperedges make the same state. *)
        {{{1, 2}, {1, 3}} -> {{1, 2}, {1, 3}, {2, 4}, {3, 4}}, {{1, 2}, {1, 3}}, 3, 122, 22},
        {{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {2, 4}, {3, 4}}, {{1, 1}, {1, 1}}, 3, 3082, 918},
        (* Different rules make the same hyperedge. *)
        {{{{1, 2}} -> {{2, 1}}, {{1, 2}} -> {{2, 1}, {1}}, {{1, 2}, {1}} -> {{1, 2}}}, {{1, 2}}, 4, 58, 36},
        (* Nothing is deduplicated. *)
        {{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}}, {{1, 2}, {1, 3}}, 5, 188, 188},
        {{{1}} -> {{1}, {2, 2}}, {{1}}, 4, 9, 9},
        {{{}} -> {{}, {1}}, {{}}, 3, 7, 7}};
    ),
    "tests" -> With[{
        triangleRule = $triangleRule, triangle = $triangle, twoStepRules = $twoStepRules,
        shortcutRule = $shortcutRule, systems = $systems}, {
      (* Symbol Leak *)
      testSymbolLeak[generateDeduplicated[twoStepRules, triangle, MaxGeneration -> 6]],

      (* Parameters *)
      VerificationTest[
        SetReplaceSystemParameters[HypergraphSubstitutionSystem],
        {MaxGeneration, MaxDestroyerEvents, MaxEvents, TokenDeduplication}],

      testUnevaluated[
        GenerateMultihistory[HypergraphSubstitutionSystem[triangleRule], TokenDeduplication -> #][triangle],
        {GenerateMultihistory::invalidParameter}] & /@ {"Any", All, True},

      testUnevaluated[
        GenerateMultihistory[
          HypergraphSubstitutionSystem[triangleRule], TokenDeduplication -> "SameContext", MaxDestroyerEvents -> 2][
          triangle],
        {GenerateMultihistory::tokenDeduplicationNotMultiway}],

      testUnevaluated[
        GenerateSingleHistory[HypergraphSubstitutionSystem[triangleRule], TokenDeduplication -> "SameContext"][
          triangle],
        {GenerateSingleHistory::tokenDeduplicationNotMultiway}],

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

      (* Unfolding gives the history without deduplication, with the same indices. *)
      Function[{rules, init, generation, tokenCount, deduplicatedTokenCount}, With[{
          multihistory = generate[rules, init, MaxGeneration -> generation],
          deduplicatedMultihistory = generateDeduplicated[rules, init, MaxGeneration -> generation]}, {
        VerificationTest[
          Length /@ {Normal[Last[multihistory]["Expressions"]], Normal[Last[deduplicatedMultihistory]["Expressions"]]},
          {tokenCount, deduplicatedTokenCount}],
        VerificationTest[
          eventLists[Unfold[deduplicatedMultihistory, generation]], eventLists[multihistory]]
      }]] @@@ systems
    }]
  |>
|>
