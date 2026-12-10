<|
  "Unfold" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* These will not be necessary once we have properties. *)
      historyLists[Multihistory[_, data_]] := Normal /@ Lookup[
        data, {"Expressions", "EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations"}];
      tokenContents[Multihistory[_, data_]] := Normal @ data["Expressions"];

      sameContentsTokenPairs[multihistory_] := With[{contents = tokenContents[multihistory]},
        Select[Subsets[Range[Length[contents]], {2}], SameQ @@ contents[[#]] &]];

      (* Merges the tokens with the same contents until there are none left. *)
      deduplicateSameContents[multihistory_] := NestWhile[
        DeduplicateTokens[#, Sequence @@ First[sameContentsTokenPairs[#]]] &,
        multihistory,
        sameContentsTokenPairs[#] =!= {} &];

      (* Tokens are {s, t, m, t, y, m, w, z, w}. *)
      $branchingMultihistory = GenerateMultihistory[
        MultisetSubstitutionSystem[{{s} -> {t, m}, {s} -> {t, y}, {y} -> {m}, {t, m} -> {w}, {t, y} -> {z}}]] @ {s};

      $loopRules = {{a} -> {b}, {b} -> {a}};
      $branchingLoopRules = {{a} -> {b, c}, {b} -> {a}, {c, a} -> {d}, {d} -> {a}};

      $systems = {
        {{{s} -> {t, m}, {s} -> {t, y}, {y} -> {m}, {t, m} -> {w}, {t, y} -> {z}}, {}, {s}},
        {$branchingLoopRules, MaxGeneration -> 6, {a}},
        {{x, x} -> {y}, {}, {x, x, x}},
        {{{x} -> {x, y}, {x, y} -> {x}}, MaxGeneration -> 3, {x, x}},
        {{a_, b_} /; a < b :> {a + b}, MaxGeneration -> 2, Range[4]},
        {{a_, b_} :> {a + b}, MaxEvents -> 20, {1, 2, 3}},
        {{x_, y_} /; OddQ[x + y] :> {x + y}, MaxDestroyerEvents -> 1, Range[10]},
        (* Multiple instantiations of the same inputs *)
        {{{a___, b___}} :> {{a}, {b}}, MaxGeneration -> 2, {{1, 2}, {1, 2}}},
        {{a__, b__} /; OrderedQ[{a, b}] :> {{a}, {b}},
         {MaxGeneration -> 1, MinEventInputs -> 3, MaxEventInputs -> 3},
         {1, 2, 3}},
        (* No inputs *)
        {{{} :> {0}, {} :> {1}, {0} -> {2}}, {}, {}},
        (* New atoms *)
        {{{x_, y_}, {x_, z_}} :> Module[{w}, {{x, y}, {x, w}, {y, w}, {z, w}}],
         {MaxGeneration -> 2, MaxEvents -> 30},
         {{0, 0}, {0, 0}}}};
    ),
    "tests" -> With[{branchingMultihistory = $branchingMultihistory}, {
      testSymbolLeak[Unfold[DeduplicateTokens[branchingMultihistory, 2, 4]]],

      (* Arguments *)

      testUnevaluated[Unfold[branchingMultihistory, #], {Unfold::invalidGeneration}] & /@ {-1, "x", {1}},
      testUnevaluated[Unfold[-1] @ branchingMultihistory, {Unfold::invalidGeneration}],
      testUnevaluated[Unfold[branchingMultihistory, 1, 2], {Unfold::unexpectedArguments}],
      testUnevaluated[Unfold[1, 2] @ branchingMultihistory, {Unfold::unexpectedArguments}],
      (* Multiset multihistories have no vertices, so there are no options. *)
      testUnevaluated[Unfold[branchingMultihistory, "UniqueVertices" -> False], {Unfold::unexpectedArguments}],
      testUnevaluated[Unfold[branchingMultihistory, 1, "UniqueVertices" -> False], {Unfold::unexpectedArguments}],
      testUnevaluated[Unfold[1] @ cookie, {Unfold::unknownObject}],
      testUnevaluated[Unfold[cookie, 1], {}], (* might be an operator form *)

      (* Unfolded multihistories *)

      (* Tokens and events are created in the same order as in GenerateMultihistory. *)
      Function[{rules, parameters, init},
          With[{multihistory = GenerateMultihistory[MultisetSubstitutionSystem[rules], parameters] @ init},
            VerificationTest[historyLists @ Unfold @ multihistory, historyLists @ multihistory]]] @@@
        $systems,

      VerificationTest[Unfold[2] @ branchingMultihistory, Unfold[branchingMultihistory, 2]],
      VerificationTest[Unfold[] @ branchingMultihistory, Unfold[branchingMultihistory]],
      VerificationTest[Unfold[branchingMultihistory, Infinity], Unfold[branchingMultihistory]],
      VerificationTest[Unfold[branchingMultihistory, 1.5], Unfold[branchingMultihistory, 1]],
      VerificationTest[Unfold[Unfold[branchingMultihistory]], Unfold[branchingMultihistory]],

      VerificationTest[
        Normal @ Last[Unfold[branchingMultihistory]][#], Normal @ Last[branchingMultihistory][#]] & /@
          {"Rules", "TerminationReason"},

      VerificationTest[
        historyLists @ Unfold @ GenerateMultihistory[AtomicStateSystem[{1 -> 3, 2 -> 3, 0 -> 1, 0 -> 2}]][0],
        {{0, 1, 2, 3, 3}, {0, 3, 4, 1, 2}, {{}, {1}, {1}, {2}, {3}}, {{1}, {2}, {3}, {4}, {5}}, {0, 1, 1, 2, 2}}],

      (* Generations *)

      Table[
        With[{generation = generation},
          VerificationTest[
            historyLists @ Unfold[
              GenerateMultihistory[MultisetSubstitutionSystem[$branchingLoopRules], MaxGeneration -> 6] @ {a},
              generation],
            historyLists @ GenerateMultihistory[
              MultisetSubstitutionSystem[$branchingLoopRules], MaxGeneration -> generation] @ {a}]],
        {generation, 0, 6}],

      VerificationTest[
        historyLists @ Unfold[branchingMultihistory, 1],
        {{s, t, m, t, y}, {0, 1, 2}, {{}, {1}, {1}}, {{1}, {2, 3}, {4, 5}}, {0, 1, 1}}],

      (* Folded multihistories *)

      VerificationTest[
        historyLists @ Unfold[DeduplicateTokens[branchingMultihistory, ##]], historyLists @ branchingMultihistory] & @@@
          {{2, 4}, {3, 6}, {7, 9}},

      (* Merging tokens with the same contents does not change what a complete multihistory unfolds into. *)
      Function[{rules, parameters, init},
          VerificationTest[
            Unfold[
              deduplicateSameContents[GenerateMultihistory[MultisetSubstitutionSystem[rules], parameters] @ init],
              Lookup[parameters, MaxGeneration, Infinity]],
            Unfold @ GenerateMultihistory[MultisetSubstitutionSystem[rules], parameters] @ init]] @@@
        $systems[[{1, 2, 3, 4, 5, 8, 9, 10}]],

      VerificationTest[
        historyLists @ deduplicateSameContents @ branchingMultihistory,
        {{s, t, m, y, w, z},
         {0, 1, 2, 3, 4, 5},
         {{}, {1}, {1}, {4}, {2, 3}, {2, 4}},
         {{1}, {2, 3}, {2, 4}, {3}, {5}, {6}},
         {0, 1, 1, 2, 2, 2}}],

      (* Merging t and m lets the event {t, m} -> {w} use two instances of t in either order. *)
      VerificationTest[
        historyLists @ Unfold[DeduplicateTokens[branchingMultihistory, 2, 3]],
        {{s, t, t, t, y, m, w, w, z, w},
         {0, 1, 2, 3, 4, 4, 5, 4},
         {{}, {1}, {1}, {5}, {2, 3}, {3, 2}, {4, 5}, {4, 6}},
         {{1}, {2, 3}, {4, 5}, {6}, {7}, {8}, {9}, {10}},
         {0, 1, 1, 2, 2, 2, 2, 3}}],

      (* Only the events of the multihistory are used. The rules could also be applied to b. *)
      VerificationTest[
        historyLists @ Unfold @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{{a} -> {b}, {b} -> {c}}], MaxEvents -> 1] @ {a, a}, 1, 2],
        {{a, a, b, b}, {0, 1, 1}, {{}, {1}, {2}}, {{1, 2}, {3}, {4}}, {0, 1, 1}}],

      (* Events that were not merged because of different output counts are both created for all inputs. *)
      VerificationTest[
        historyLists @ Unfold @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{x_} :> ConstantArray[0, x]], MaxGeneration -> 1] @ {1, 2},
          1,
          2],
        {{1, 1, 0, 0, 0, 0, 0, 0},
         {0, 1, 1, 1, 1},
         {{}, {1}, {1}, {2}, {2}},
         {{1, 2}, {3}, {4, 5}, {6}, {7, 8}},
         {0, 1, 1, 1, 1}}],

      (* Events with the same inputs are ordered by their rules even if the multihistory has them in another order. *)
      VerificationTest[
        historyLists @ Unfold @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{{1} -> {3}, {2} -> {4}}]] @ {2, 1}, 1, 2],
        {{2, 2, 3, 4, 3, 4}, {0, 1, 2, 1, 2}, {{}, {1}, {1}, {2}, {2}}, {{1, 2}, {3}, {4}, {5}, {6}}, {0, 1, 1, 1, 1}}],

      (* Loops *)

      (* A folded loop can be unfolded further than the multihistory it was made from. *)
      Table[
        With[{generation = generation},
          VerificationTest[
            historyLists @ Unfold[
              deduplicateSameContents[
                GenerateMultihistory[MultisetSubstitutionSystem[#], MaxGeneration -> 6] @ {a}],
              generation],
            historyLists @ GenerateMultihistory[MultisetSubstitutionSystem[#], MaxGeneration -> generation] @ {a}]],
        {generation, {0, 3, 6, 9}}] & /@ {$loopRules, $branchingLoopRules},

      VerificationTest[
        TimeConstrained[
          Unfold @ deduplicateSameContents[
            GenerateMultihistory[MultisetSubstitutionSystem[$loopRules], MaxGeneration -> 6] @ {a}],
          0.2,
          "not finished"],
        "not finished"],

      (* Multiple tokens in the same state *)

      VerificationTest[
        historyLists @ Unfold @ DeduplicateTokens[
          GenerateMultihistory[MultisetSubstitutionSystem[{x, x} -> {y}]] @ {x, x}, 1, 2],
        {{x, x, y, y}, {0, 1, 1}, {{}, {1, 2}, {2, 1}}, {{1, 2}, {3}, {4}}, {0, 1, 1}}],

      VerificationTest[
        historyLists @ Unfold[
          deduplicateSameContents[
            GenerateMultihistory[MultisetSubstitutionSystem[{x} -> {x, x}], MaxGeneration -> 2] @ {x}],
          4],
        historyLists @ GenerateMultihistory[MultisetSubstitutionSystem[{x} -> {x, x}], MaxGeneration -> 4] @ {x}],

      (* Conversion *)

      VerificationTest[
        SetReplaceTypeConvert[WolframModelEvolutionObject] @ Unfold @ DeduplicateTokens[branchingMultihistory, 2, 4],
        SetReplaceTypeConvert[WolframModelEvolutionObject] @ branchingMultihistory]
    }]
  |>
|>
