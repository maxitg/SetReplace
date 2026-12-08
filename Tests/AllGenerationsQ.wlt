<|
  "AllGenerationsQ" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];
      Global`hypergraphHistory = SetReplace`PackageScope`hypergraphHistory;

      generate[rules_, init_, generation_] :=
        GenerateMultihistory[HypergraphSubstitutionSystem[rules], MaxGeneration -> generation] @ init;

      $binaryTreeRule = {{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}};
      $cycleRule = {{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}};
      $pathRule = {{1, 2}} -> {{2, 3}};
    ),
    "tests" -> With[{binaryTreeRule = $binaryTreeRule, cycleRule = $cycleRule, pathRule = $pathRule}, {
      testSymbolLeak[
        AllGenerationsQ[
          DeduplicateTokens[generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 2], {{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}]]],

      (* Arguments *)

      With[{
          multihistory = generate[{{1, 2}} -> {{2, 1}}, {{1, 2}}, 3],
          multisetMultihistory =
            GenerateMultihistory[MultisetSubstitutionSystem[{{a_, b_}} :> {{b, a}}], MaxGeneration -> 1] @ {{1, 2}}}, {
        testUnevaluated[AllGenerationsQ[multihistory, 1], {AllGenerationsQ::unexpectedArguments}],
        testUnevaluated[AllGenerationsQ[multihistory, "$$$invalid$$$" -> 1], {AllGenerationsQ::optx}],
        testUnevaluated[AllGenerationsQ[] @ cookie, {AllGenerationsQ::unknownObject}],
        testUnevaluated[AllGenerationsQ[multisetMultihistory], {AllGenerationsQ::noPropertyPath}],
        VerificationTest[AllGenerationsQ[] @ multihistory, AllGenerationsQ[multihistory]],
        (* The folded multihistory has two states, in which the hyperedge has different directions. *)
        With[{folded = DeduplicateTokens[multihistory, 1, 3]}, {
          VerificationTest[AllGenerationsQ[folded, MaxItems -> 2]],
          testUnevaluated[AllGenerationsQ[folded, MaxItems -> 1], {AllGenerationsQ::tooManyStates}]
        }]
      }],

      (* Generated multihistories *)

      (* Matches are left in the last generation. *)
      VerificationTest[AllGenerationsQ[generate[##]], False] & @@@ {
        {binaryTreeRule, {{1, 2}, {1, 3}}, 2},
        {cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 2},
        {{{1, 2}} -> {{2, 1}}, {{1, 2}}, 3},
        {{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}}, 1}},

      (* No matches are left. *)
      VerificationTest[AllGenerationsQ[generate[{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}}, #]]] & /@
        {3, 5, Infinity},

      (* Some events are missing. *)
      VerificationTest[AllGenerationsQ[#], False] & /@ {
        GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 3}}], MaxEvents -> 2] @
          {{1, 2}, {2, 3}, {3, 4}},
        GenerateSingleHistory[HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 3}}]] @ {{1, 2}, {2, 3}, {3, 4}}},

      (* Deduplicated tokens *)

      (* All tokens of the cycle are merged into the three initial ones, which every event replaces with themselves. *)
      With[{multihistory = generate[cycleRule, {{1, 2}, {2, 3}, {3, 1}}, 2]}, {
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, {{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}]]],
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, {{1, 4, 7}, {2, 5, 8}}]], False],
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, 1, 4]], False]
      }],

      (* The hyperedge moves along a path, and the names of the two vertices it has are used again. *)
      With[{multihistory = generate[pathRule, {{1, 2}}, 3]}, {
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, 1, 3]]],
        VerificationTest[
          Unfold[DeduplicateTokens[multihistory, 1, 3], 6], generate[pathRule, {{1, 2}}, 6]],
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, 1, 4]]]
      }],

      (* A state can have any number of copies of the hyperedge. *)
      With[{multihistory = generate[{{1, 2}} -> {{1, 2}, {1, 2}}, {{1, 2}}, 2]}, {
        VerificationTest[AllGenerationsQ[DeduplicateTokens[multihistory, {Range[7]}]]],
        VerificationTest[
          Unfold[DeduplicateTokens[multihistory, {Range[7]}], 4],
          generate[{{1, 2}} -> {{1, 2}, {1, 2}}, {{1, 2}}, 4]]
      }],

      (* Multihistories that are not made by DeduplicateTokens *)

      (* The same path, in which the hyperedge {1} keeps vertex 1, so the new vertex cannot be named 1. *)
      VerificationTest[
        AllGenerationsQ[
          hypergraphHistory[
            {pathRule}, 2, Infinity, "Complete", {{1, 2}, {2, 1}}, {0, 1, 1}, {{}, {1}, {2}}, {{1}, {2}, {1}},
            {0, 1, 2}]]],
      VerificationTest[
        AllGenerationsQ[
          hypergraphHistory[
            {pathRule},
            2,
            Infinity,
            "Complete",
            {{1, 2}, {1}, {2, 1}},
            {0, 1, 1},
            {{}, {1}, {3}},
            {{1, 2}, {3}, {1}},
            {0, 1, 2}]],
        False],

      (* The second event does not move the hyperedge. *)
      VerificationTest[
        AllGenerationsQ[
          hypergraphHistory[
            {pathRule}, 2, Infinity, "Complete", {{1, 2}, {2, 1}}, {0, 1, 1}, {{}, {1}, {2}}, {{1}, {2}, {2}},
            {0, 1, 2}]],
        False],

      (* Two events with the same rule and inputs. *)
      VerificationTest[
        AllGenerationsQ[
          hypergraphHistory[
            {{{1, 2}} -> {{1, 2}}}, 2, Infinity, "Complete", {{1, 2}}, {0, 1, 1}, {{}, {1}, {1}}, {{1}, {1}, {1}},
            {0, 1, 1}]],
        False],
      VerificationTest[
        AllGenerationsQ[
          hypergraphHistory[
            {{{1, 2}} -> {{1, 2}}}, 2, Infinity, "Complete", {{1, 2}}, {0, 1}, {{}, {1}}, {{1}, {1}}, {0, 1}]]]
    }]
  |>
|>
