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

      (* Deduplicated tokens can have multiple creator events, which WolframModelEvolutionObject cannot represent. *)
      With[{
          foldedMultihistory = DeduplicateTokens[#, 1, 3] & @
            GenerateMultihistory[MultisetSubstitutionSystem[{{a} -> {b}, {b} -> {a}}], MaxGeneration -> 2] @ {a}}, {
        testUnevaluated[
          SetReplaceTypeConvert[WolframModelEvolutionObject] @ foldedMultihistory,
          {SetReplaceTypeConvert::foldedMultisetMultihistory}],

        VerificationTest[
          (#["EventsCount"] &) @ SetReplaceTypeConvert[WolframModelEvolutionObject] @ Unfold[foldedMultihistory, 5],
          5]
      }]
    }
  |>
|>
