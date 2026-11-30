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

      VerificationTest[
        ({#["CompleteGenerationsCount"],
          #["GenerationComplete", 2],
          #["FinalState", "IncludePartialGenerations" -> False]} &) @
          SetReplaceTypeConvert[WolframModelEvolutionObject] @
            GenerateSingleHistory[MultisetSubstitutionSystem[{a_} :> {a + 1}], MaxGeneration -> 3] @ {0},
        {3, True, {3}}],

      VerificationTest[
        ({#["CompleteGenerationsCount"],
          #["AllEventsCount"],
          #["AllEventsCount", "IncludePartialGenerations" -> False]} &) @
          SetReplaceTypeConvert[WolframModelEvolutionObject] @
            GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxGeneration -> 2] @ {1, 2, 3},
        {2, 18, 18}],

      With[{evolution = SetReplaceTypeConvert[WolframModelEvolutionObject] @
          GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxEvents -> 3] @ {1, 2, 3}},
        testUnevaluated[
          evolution["AllEventsCount", "IncludePartialGenerations" -> False],
          {WolframModelEvolutionObject::missingMaxCompleteGeneration}
        ]
      ]
    }
  |>
|>
