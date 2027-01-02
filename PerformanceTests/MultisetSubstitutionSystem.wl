<|
  "Multiset addition" -> GenerateMultihistory[
    MultisetSubstitutionSystem[{a_, b_} :> {a + b}],
    MaxGeneration -> 2, MinEventInputs -> 2, MaxEventInputs -> 2] @ {1, 2, 3, 4},
  "Multiset addition, single history" -> GenerateSingleHistory[
    MultisetSubstitutionSystem[{a_, b_} :> {a + b}]] @ Range[32]
|>
