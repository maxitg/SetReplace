<|
  "TokenEventSystem" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* This will not be necessary once we have properties. *)
      tokenEventData[multihistory_Multihistory] := Last @ SetReplaceTypeConvert[TokenEventSystem] @ multihistory;
    ),
    "tests" -> {
      testSymbolLeak[
        SetReplaceTypeConvert[TokenEventSystem] @
          GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}]] @ {1, 2, 3}],

      VerificationTest[
        SetReplaceObjectType @ SetReplaceTypeConvert[TokenEventSystem] @
          GenerateMultihistory[MultisetSubstitutionSystem[{1} -> {2}]] @ {1},
        SetReplaceType[TokenEventSystem, 0]],

      VerificationTest[
        tokenEventData @ GenerateMultihistory[
          MultisetSubstitutionSystem[{{a_, b_} /; a < b :> {a + b}, {3} -> {}}], MaxEvents -> 4] @ {1, 2, 3},
        <|"TerminationReason" -> "MaxEvents",
          "Tokens" -> {1, 2, 3, 3, 4},
          "EventRuleIndices" -> {0, 2, 1, 2, 1},
          "EventInputs" -> {{}, {3}, {1, 2}, {4}, {1, 3}},
          "EventOutputs" -> {{1, 2, 3}, {}, {4}, {}, {5}},
          "EventGenerations" -> {0, 1, 1, 2, 1}|>],

      (* Saving and loading *)
      With[{multihistory = GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}]] @ {1, 2, 3}},
        VerificationTest[BinaryDeserialize @ BinarySerialize @ multihistory, multihistory]
      ],

      (* Damaged multihistories, and ones created before TokenEventSystem existed *)
      With[{
          multihistory = GenerateMultihistory[MultisetSubstitutionSystem[{n_} :> {n + 1}], MaxEvents -> 3] @ {0},
          tokenEventKeys = {
            "TerminationReason", "Tokens", "EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations"}},
        Function[{type, damage},
          With[{damagedMultihistory = damage[multihistory]},
            testUnevaluated[SetReplaceTypeConvert[type] @ damagedMultihistory,
                            SetReplaceTypeConvert::corruptMultihistory]
          ]
        ] @@@ Tuples[{
          {TokenEventSystem, WolframModelEvolutionObject},
          Join[
            {MapAt[KeyDrop["TokenEventMultihistory"], 2],
             MapAt[AtomicStateSystem &, {2, Key["TokenEventMultihistory"], 1, 1}]},
            Function[key, MapAt[KeyDrop[key], {2, Key["TokenEventMultihistory"], 2}]] /@ tokenEventKeys]}]
      ],

      testUnevaluated[
          SetReplaceTypeConvert[WolframModelEvolutionObject] @ Multihistory[SetReplaceType[#1, 0], #2],
          SetReplaceTypeConvert::corruptMultihistory] & @@@
        Tuples[{
          {HypergraphSubstitutionSystem, MultisetSubstitutionSystem, AtomicStateSystem},
          {<|"Rules" -> {}|>, Last @ GenerateMultihistory[HypergraphSubstitutionSystem[{}]][{}] // KeyDrop["Rules"]}}],

      (* The same evolution of different systems is the same object, unlike the objects of these systems. *)
      With[{
          atomic = GenerateMultihistory[AtomicStateSystem[{a_ :> a + 1, 1 -> 5}], MaxGeneration -> 2] @ 0,
          multiset = GenerateMultihistory[MultisetSubstitutionSystem[{{a_} :> {a + 1}, {1} -> {5}}],
                                          MaxGeneration -> 2] @ {0}}, {
        VerificationTest[atomic =!= multiset],
        VerificationTest[SameQ @@ SetReplaceTypeConvert[TokenEventSystem] /@ {atomic, multiset}],
        VerificationTest[tokenEventData[atomic]["Tokens"], {0, 1, 2, 5}]
      }],

      (* It does not specify the rules, so it can't be converted back or evolved. *)
      With[{
          tokenEventMultihistory = SetReplaceTypeConvert[TokenEventSystem] @
            GenerateMultihistory[MultisetSubstitutionSystem[{1} -> {2}]] @ {1}},
        testUnevaluated[SetReplaceTypeConvert[MultisetSubstitutionSystem] @ tokenEventMultihistory,
                        SetReplaceTypeConvert::noConversionPath]
      ],
      testUnevaluated[
        GenerateMultihistory[TokenEventSystem[{1} -> {2}]] @ {1}, GenerateMultihistory::unknownSystem]
    }
  |>
|>
