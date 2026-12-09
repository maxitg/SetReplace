<|
  "DeduplicateTokens" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* These will not be necessary once we have properties. *)
      historyLists[Multihistory[_, data_]] := Normal /@ Lookup[
        data, {"Expressions", "EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations"}];

      (* Tokens are {s, t, m, t, y, m, w, z, w}. *)
      $branchingMultihistory = GenerateMultihistory[
        MultisetSubstitutionSystem[{{s} -> {t, m}, {s} -> {t, y}, {y} -> {m}, {t, m} -> {w}, {t, y} -> {z}}]] @ {s};

      $loopMultihistory =
        GenerateMultihistory[MultisetSubstitutionSystem[{{a} -> {b}, {b} -> {a}}], MaxGeneration -> 6] @ {a};
    ),
    "tests" -> With[{branchingMultihistory = $branchingMultihistory}, {
      testSymbolLeak[DeduplicateTokens[branchingMultihistory, 2, 4]],

      (* Arguments *)

      testUnevaluated[DeduplicateTokens[branchingMultihistory, ##],
                      {DeduplicateTokens::invalidPropertyArgumentCount}] & @@@ {{}, {1}, {1, 2, 3}},
      testUnevaluated[DeduplicateTokens[##] @ branchingMultihistory,
                      {DeduplicateTokens::invalidPropertyArgumentCount}] & @@@ {{}, {1}, {1, 2, 3}},
      (* Merges are not checked for this system, so there are no options. *)
      testUnevaluated[DeduplicateTokens[branchingMultihistory, 2, 4, "AllGenerations" -> False],
                      {DeduplicateTokens::invalidPropertyArgumentCount}],

      testUnevaluated[DeduplicateTokens[branchingMultihistory, 1, #], {DeduplicateTokens::invalidToken}] & /@
        {0, 10, -1, 1.5, "x", MultihistoryToken[10], MultihistoryToken[], MultihistoryEvent[1]},
      testUnevaluated[DeduplicateTokens[branchingMultihistory, 10, 1], {DeduplicateTokens::invalidToken}],

      testUnevaluated[DeduplicateTokens[1, 2] @ cookie, {DeduplicateTokens::unknownObject}],
      testUnevaluated[DeduplicateTokens[cookie, 1, 2], {}], (* might be an operator form *)

      (* Merging *)

      VerificationTest[
        historyLists @ DeduplicateTokens[branchingMultihistory, 2, 4],
        {{s, t, m, y, m, w, z, w},
         {0, 1, 2, 3, 4, 5, 4},
         {{}, {1}, {1}, {4}, {2, 3}, {2, 4}, {2, 5}},
         {{1}, {2, 3}, {2, 4}, {5}, {6}, {7}, {8}},
         {0, 1, 1, 2, 2, 2, 3}}],

      (* The token is now created by two events, and the events using it merge together with their outputs. *)
      VerificationTest[
        historyLists @ DeduplicateTokens[DeduplicateTokens[branchingMultihistory, 2, 4], 3, 5],
        {{s, t, m, y, w, z},
         {0, 1, 2, 3, 4, 5},
         {{}, {1}, {1}, {4}, {2, 3}, {2, 4}},
         {{1}, {2, 3}, {2, 4}, {3}, {5}, {6}},
         {0, 1, 1, 2, 2, 2}}],

      VerificationTest[
        DeduplicateTokens[DeduplicateTokens[branchingMultihistory, 3, 6], 2, 4],
        DeduplicateTokens[DeduplicateTokens[branchingMultihistory, 2, 4], 3, 5]],

      VerificationTest[
        DeduplicateTokens[branchingMultihistory, 4, 2], DeduplicateTokens[branchingMultihistory, 2, 4]],

      (* Lists of tokens *)

      VerificationTest[
        DeduplicateTokens[branchingMultihistory, #], DeduplicateTokens[branchingMultihistory, 2, 4]] & /@
          {{{2, 4}}, {{4, 2, 4}, {}, {3}}, {{MultihistoryToken[2], 4}}},
      VerificationTest[
        DeduplicateTokens[{{2, 4}}] @ branchingMultihistory, DeduplicateTokens[branchingMultihistory, 2, 4]],
      VerificationTest[
        DeduplicateTokens[branchingMultihistory, {{2, 4}, {3, 6}}],
        DeduplicateTokens[DeduplicateTokens[branchingMultihistory, 2, 4], 3, 5]],
      (* Tokens 7 and 9 are merged by the other two merges already. *)
      VerificationTest[
        DeduplicateTokens[branchingMultihistory, {{2, 4}, {3, 6}, {7, 9}}],
        DeduplicateTokens[branchingMultihistory, {{2, 4}, {3, 6}}]],
      VerificationTest[
        historyLists @ DeduplicateTokens[branchingMultihistory, {}], historyLists @ branchingMultihistory],
      testUnevaluated[DeduplicateTokens[branchingMultihistory, #], {DeduplicateTokens::invalidTokenLists}] & /@
        {{2, 4}, {{2, 4}, 3}},
      testUnevaluated[DeduplicateTokens[branchingMultihistory, {{2, 10}}], {DeduplicateTokens::invalidToken}],

      VerificationTest[
        DeduplicateTokens[branchingMultihistory, MultihistoryToken[2], 4],
        DeduplicateTokens[branchingMultihistory, 2, 4]],

      VerificationTest[
        DeduplicateTokens[MultihistoryToken[2], MultihistoryToken[4]] @ branchingMultihistory,
        DeduplicateTokens[branchingMultihistory, 2, 4]],

      VerificationTest[
        historyLists @ DeduplicateTokens[branchingMultihistory, 5, 5], historyLists @ branchingMultihistory],

      (* The contents of the token with the smallest index are kept. *)
      VerificationTest[
        historyLists @ DeduplicateTokens[branchingMultihistory, 8, 7],
        {{s, t, m, t, y, m, w, w},
         {0, 1, 2, 3, 4, 5, 4},
         {{}, {1}, {1}, {5}, {2, 3}, {4, 5}, {4, 6}},
         {{1}, {2, 3}, {4, 5}, {6}, {7}, {7}, {8}},
         {0, 1, 1, 2, 2, 2, 3}}],

      (* Events with different rules are not merged. *)
      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{{1} -> {3}, {2} -> {4}}]] @ {1, 2}, 1, 2],
        {{1, 3, 4}, {0, 1, 2}, {{}, {1}, {1}}, {{1, 1}, {2}, {3}}, {0, 1, 1}}],

      (* Merged events get the smallest generation, here from the second of the events {x} -> {y}. *)
      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{{a} -> {c}, {c} -> {x}, {b, b} -> {x}, {x} -> {y}}]] @
            {a, b, b},
          5,
          7],
        {{a, b, b, c, x, y, x, y},
         {0, 1, 2, 4, 3, 3, 4},
         {{}, {1}, {4}, {5}, {2, 3}, {3, 2}, {7}},
         {{1, 2, 3}, {4}, {5}, {6}, {5}, {7}, {8}},
         {0, 1, 2, 2, 1, 1, 2}}],

      (* Events with the same inputs in a different order are not merged. The events using both merged tokens are, as
         they now have the same sequence of inputs. *)
      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{_, _} -> {0}], MaxGeneration -> 1] @ {1, 2, 3}, 2, 3],
        {{1, 2, 0, 0, 0}, {0, 1, 1, 1}, {{}, {1, 2}, {2, 1}, {2, 2}}, {{1, 2, 2}, {3}, {4}, {5}}, {0, 1, 1, 1}}],

      (* Loops *)

      VerificationTest[
        historyLists @ DeduplicateTokens[$loopMultihistory, 1, 3],
        {{a, b}, {0, 1, 2}, {{}, {1}, {2}}, {{1}, {2}, {1}}, {0, 1, 2}}],

      (* Only the events after the merged tokens are merged, so a longer loop remains. *)
      VerificationTest[
        historyLists @ DeduplicateTokens[$loopMultihistory, 2, 6],
        {{a, b, a, b, a},
         {0, 1, 2, 1, 2, 1},
         {{}, {1}, {2}, {3}, {4}, {5}},
         {{1}, {2}, {3}, {4}, {5}, {2}},
         {0, 1, 2, 3, 4, 5}}],

      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{x} -> {x}], MaxGeneration -> 3] @ {x}, 1, 2],
        {{x}, {0, 1}, {{}, {1}}, {{1}, {1}}, {0, 1}}],

      (* Multiple tokens in the same state *)

      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{x, x} -> {y}]] @ {x, x}, 1, 2],
        {{x, y}, {0, 1}, {{}, {1, 1}}, {{1, 1}, {2}}, {0, 1}}],

      VerificationTest[
        historyLists /@ FoldList[
          DeduplicateTokens[#1, 1, #2] &,
          GenerateMultihistory[MultisetSubstitutionSystem[{x} -> {x, x}], MaxGeneration -> 2] @ {x},
          {2, 2}],
        {{{x, x, x, x, x, x, x},
          {0, 1, 1, 1},
          {{}, {1}, {2}, {3}},
          {{1}, {2, 3}, {4, 5}, {6, 7}},
          {0, 1, 2, 2}},
         {{x, x, x, x}, {0, 1, 1}, {{}, {1}, {2}}, {{1}, {1, 2}, {3, 4}}, {0, 1, 2}},
         {{x}, {0, 1}, {{}, {1}}, {{1}, {1, 1}}, {0, 1}}}],

      (* Multiple instantiations *)

      (* Events that only differ by an instantiation are different, they are merged in order instead. *)
      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{{a___, b___}} :> {{a}, {b}}], MaxGeneration -> 1] @
            {{1, 2}, {1, 2}},
          1,
          2],
        {{{1, 2}, {}, {1, 2}, {1}, {2}, {1, 2}, {}},
         {0, 1, 1, 1},
         {{}, {1}, {1}, {1}},
         {{1, 1}, {2, 3}, {4, 5}, {6, 7}},
         {0, 1, 1, 1}}],

      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{{a___, b___}} :> {{a}, {b}}], MaxGeneration -> 1] @
            {{1, 2}, {1}},
          1,
          2],
        {{{1, 2}, {}, {1, 2}, {1}, {2}, {1, 2}, {}},
         {0, 1, 1, 1},
         {{}, {1}, {1}, {1}},
         {{1, 1}, {2, 3}, {4, 5}, {6, 7}},
         {0, 1, 1, 1}}],

      (* Events with different numbers of outputs are not merged. *)
      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{x_} :> ConstantArray[0, x]], MaxGeneration -> 1] @ {1, 2},
          1,
          2],
        {{1, 0, 0, 0}, {0, 1, 1}, {{}, {1}, {1}}, {{1, 1}, {2}, {3, 4}}, {0, 1, 1}}],

      (* Other properties *)

      VerificationTest[
        Normal @ Last[DeduplicateTokens[branchingMultihistory, 2, 4]][#], Normal @ Last[branchingMultihistory][#]] & /@
          {"Rules", "TerminationReason"},

      VerificationTest[
        historyLists @ DeduplicateTokens[
          GenerateMultihistory[AtomicStateSystem[{1 -> 3, 2 -> 3, 0 -> 1, 0 -> 2}]][0], 4, 5],
        {{0, 1, 2, 3}, {0, 3, 4, 1, 2}, {{}, {1}, {1}, {2}, {3}}, {{1}, {2}, {3}, {4}, {4}}, {0, 1, 1, 2, 2}}],

      VerificationTest[
        SetReplaceObjectType @ DeduplicateTokens[
          GenerateMultihistory[AtomicStateSystem[{1 -> 3, 2 -> 3, 0 -> 1, 0 -> 2}]][0], 4, 5],
        SetReplaceType[MultisetSubstitutionSystem, 0]]
    }]
  |>
|>
