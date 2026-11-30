<|
  "Multiset -> WolframModelEvolutionObject" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];
    ),
    "tests" -> {
      VerificationTest[
        (VertexCount @ #["ExpressionsEventsGraph"] &) @
          SetReplaceTypeConvert[WolframModelEvolutionObject] @
            GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxGeneration -> 1] @ {1, 2, 3},
        15],

      VerificationTest[
        (#["EventsCount"] &) @
          SetReplaceTypeConvert[WolframModelEvolutionObject] @
            GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxEvents -> 10] @ {1, 2, 3},
        10],

      (* MaxGeneration is not a termination reason of MultisetSubstitutionSystem, but it is one of WolframModel *)
      VerificationTest[
        (#["TerminationReason"] &) @
          SetReplaceTypeConvert[WolframModelEvolutionObject] @
            GenerateMultihistory[MultisetSubstitutionSystem[#1], #2] @ #3,
        #4
      ] & @@@ {
        {{a_} :> {a + 1}, MaxGeneration -> 2, {1}, "MaxGenerations"},
        {{a_} :> {a + 1}, MaxGeneration -> 0, {1}, "MaxGenerations"},
        {{a_} /; a < 2 :> {a + 1}, MaxGeneration -> 5, {1}, "FixedPoint"},
        {{a_} /; a < 2 :> {a + 1}, MaxEvents -> Infinity, {1}, "FixedPoint"},
        {{a_} :> {a + 1}, {MaxGeneration -> 5, MaxEvents -> 2}, {1}, "MaxEvents"}},

      (* Multihistories generated before the parameters were stored *)
      VerificationTest[
        (#["TerminationReason"] &) @
          SetReplaceTypeConvert[WolframModelEvolutionObject] @
            MapAt[KeyDrop["Parameters"],
                  GenerateMultihistory[MultisetSubstitutionSystem[{a_} :> {a + 1}], MaxGeneration -> 2] @ {1},
                  2],
        "FixedPoint"],

      (* Events with no inputs have generation 0, but their outputs are not a part of the initial state *)
      VerificationTest[
        With[{evolution = SetReplaceTypeConvert[WolframModelEvolutionObject] @
                GenerateMultihistory[MultisetSubstitutionSystem[{} :> {1}], MaxEvents -> 1] @ {7}},
          {evolution["InitialState"], evolution[0], evolution["AllEventsGenerationsList"]}],
        {{7}, {7, 1}, {0}}]
    }
  |>
|>
