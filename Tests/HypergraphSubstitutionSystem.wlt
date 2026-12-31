<|
  "HypergraphSubstitutionSystem" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* These will not be necessary once we have properties. *)
      tokenEventData[multihistory_Multihistory] := Last @ SetReplaceTypeConvert[TokenEventSystem] @ multihistory;
      tokens[multihistory_Multihistory] := tokenEventData[multihistory]["Tokens"];

      (* The same as "TokenEventMultihistory", but from WolframModel *)
      wolframModelData[rules_, init_, steps_, options___] := With[{
          evolution = WolframModel[rules, init, steps, options]},
        <|"Tokens" -> evolution["AllEventsEdgesList"],
          "EventRuleIndices" -> evolution["AllEventsRuleIndices", "IncludeBoundaryEvents" -> "Initial"],
          "EventInputs" -> Prepend[evolution["AllEventsList"][[All, 2, 1]], {}],
          "EventOutputs" -> Prepend[evolution["AllEventsList"][[All, 2, 2]], Range[Length[init]]],
          "EventGenerations" -> evolution["AllEventsGenerationsList", "IncludeBoundaryEvents" -> "Initial"]|>
      ];

      (* {rule, inputs, outputs, generation} of all events in terms of contents of tokens *)
      eventContents[multihistory_Multihistory] := With[{data = tokenEventData[multihistory]},
        Sort @ MapThread[
          {#1, data["Tokens"][[#2]], data["Tokens"][[#3]], #4} &,
          Lookup[data, {"EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations"}]]
      ];

      randomHypergraph[maxLength_, maxVertex_] :=
        Table[RandomInteger[{1, maxVertex}, RandomChoice[{1, 4, 1} -> {1, 2, 3}]], RandomInteger[{1, maxLength}]];
    ),
    "tests" -> {
      testSymbolLeak[
        GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}} -> {{1, 3}, {3, 2}}], MaxGeneration -> 3] @
          {{1, 2}}],

      (* Rules *)

      testUnevaluated[GenerateMultihistory[HypergraphSubstitutionSystem[##2]] @ {{1, 2}}, {#1}] & @@@ {
        {HypergraphSubstitutionSystem::argx},
        {HypergraphSubstitutionSystem::argx, {{1}} -> {{1}}, {{1}} -> {{1}}},
        {GenerateMultihistory::invalidHypergraphRules, 1},
        {GenerateMultihistory::invalidHypergraphRules, {1, 2} -> {{1, 2}}},
        {GenerateMultihistory::invalidHypergraphRules, {{1, 2}} -> {1, 2}},
        {GenerateMultihistory::invalidHypergraphRules, {{a_, b_}} :> {{b, a}}},
        {GenerateMultihistory::invalidHypergraphRules, {{{1, 2}} -> {{1, 2}}, 1}}},

      Function[{rules, init, parameters, expectedCreatedTokens},
        VerificationTest[
          tokens @ GenerateMultihistory[HypergraphSubstitutionSystem[rules], parameters] @ init,
          Join[init, expectedCreatedTokens]]
      ] @@@ {
        {{}, {{1}}, {}, {}},
        {{{1, 2}} -> {{2, 1}}, {}, {}, {}},
        {{{1, 2}, {2, 3}} -> {{1, 3}}, {{1, 2}, {2, 3}, {3, 4}}, {}, {{1, 3}, {2, 4}, {1, 4}, {1, 4}}},
        {{{{1}} -> {{1, 1}}, {{1, 1}} -> {{1, 1, 1}}}, {{5}}, {}, {{5, 5}, {5, 5, 5}}},
        (* Different vertices of a rule can match the same vertex, but not the other way around *)
        {{{1, 2}} -> {{1}}, {{3, 3}}, {}, {{3}}},
        {{{1, 1}} -> {{1}}, {{3, 4}}, {}, {}},
        {{{1}} -> {}, {{1}, {2, 3}}, {}, {}},
        {{{1, 2}, {1, 2}} -> {{1}}, {{3, 4}, {3, 4}, {4, 3}}, MaxDestroyerEvents -> 1, {{3}}},
        (* Disconnected and empty inputs, and empty hyperedges *)
        {{{1}, {2, 3}} -> {{1, 2, 3}}, {{1}, {2}, {3, 4}}, {}, {{1, 3, 4}, {2, 3, 4}}},
        {{} -> {{1, 2}}, {{7}}, {}, {{1, 2}}},
        {{} -> {{1}}, {}, MaxGeneration -> 0, {{1}}},
        {{} -> {}, {}, {}, {}},
        {{{}} -> {{1}}, {{}, {1, 2}}, {}, {{3}}},
        (* Any expressions can be vertices, both in rules and in states *)
        {{{x_, {y}}, {{y}, _}} -> {{x_, z}, {z, _}}, {{a, "b"}, {"b", {c, d}}}, MaxGeneration -> 1,
         {{a, 1}, {1, {c, d}}}},
        {{{Key[1], 2}} -> {{2, Key[1]}}, {{Key[a], a}}, MaxGeneration -> 1, {{a, Key[a]}}},
        {{{1, 2, 3}} -> {{3, 2, 1}}, {{Hold[1 + 1], a -> b, <|1 -> 2|>}}, MaxGeneration -> 1,
         {{<|1 -> 2|>, a -> b, Hold[1 + 1]}}},
        (* These are different vertices, even though they are the same according to SameQ. *)
        {{{1., 1. + $MachineEpsilon}} -> {{1. + $MachineEpsilon, 1.}}, {{1., 1. + $MachineEpsilon}}, MaxGeneration -> 1,
         {{1. + $MachineEpsilon, 1.}}},
        (* Created vertices are the smallest positive integers that are not in the initial state *)
        {{{1, 2}} -> {{1, 3}, {3, 2}}, {{1, 2}}, MaxGeneration -> 2,
         {{1, 3}, {3, 2}, {1, 4}, {4, 3}, {3, 5}, {5, 2}}},
        {{{1, 2}} -> {{1, 3}, {3, 4}}, {{a, 2}}, MaxGeneration -> 1, {{a, 1}, {1, 3}}},
        {{{1, 2}} -> {{1, 3}, {3, 2}}, {{-7, 10^100}}, MaxGeneration -> 1, {{-7, 1}, {1, 10^100}}}},

      (* Init *)

      testUnevaluated[GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}} -> {{2, 1}}]] @ #,
                      {GenerateMultihistory::argNotInit}] & /@ {1, {1, 2}, {{1, 2}, 3}},

      (* Parameters *)

      testUnevaluated[
          GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}} -> {{2, 1}}], #1] @ {{1, 2}}, {#2}] & @@@ {
        {MaxGeneration -> -1, GenerateMultihistory::invalidParameter},
        {MaxEvents -> x, GenerateMultihistory::invalidParameter},
        {MinEventInputs -> 1, GenerateMultihistory::unknownParameter}},

      Function[{parameters, expectedTerminationReason, expectedGenerations},
        VerificationTest[
          Lookup[
            tokenEventData @ GenerateMultihistory[HypergraphSubstitutionSystem[{{1}} -> {{1}, {1}}], parameters] @
              {{1}},
            {"TerminationReason", "EventGenerations"}],
          {expectedTerminationReason, expectedGenerations}]
      ] @@@ {
        {MaxGeneration -> 0, "Complete", {0}},
        {MaxGeneration -> 2, "Complete", {0, 1, 2, 2}},
        {MaxGeneration -> 2.9, "Complete", {0, 1, 2, 2}},
        {MaxEvents -> 0, "MaxEvents", {0}},
        {MaxEvents -> 2, "MaxEvents", {0, 1, 2}},
        {MaxEvents -> 2.9, "MaxEvents", {0, 1, 2}},
        {{MaxEvents -> 10^100, MaxGeneration -> 1}, "Complete", {0, 1}},
        {MaxDestroyerEvents -> 0, "Complete", {0}},
        {{MaxDestroyerEvents -> 1.5, MaxGeneration -> 2}, "Complete", {0, 1, 2, 2}},
        {{MaxDestroyerEvents -> 10^100, MaxGeneration -> 1}, "Complete", {0, 1}}},

      VerificationTest[
        TimeConstrained[
          GenerateSingleHistory[HypergraphSubstitutionSystem[{{1}} -> {{1}}]] @ {{1}}, 0.1, "Aborted"],
        "Aborted"],

      (* An abort that is held does not stop the evaluation. *)
      VerificationTest[
        CheckAbort[
          AbortProtect[
            Abort[];
            heldAbortResult =
              tokens @ GenerateSingleHistory[HypergraphSubstitutionSystem[{{1}} -> {{1}}], MaxEvents -> 2] @ {{1}}
          ],
          heldAbortResult],
        {{1}, {1}, {1}}],

      (* Held inside Block because the unevaluated result would evolve if evaluated again after Block exits. *)
      Function[{function, value, message},
        VerificationTest[
          Block[{function = value},
            Hold[Evaluate[GenerateMultihistory[HypergraphSubstitutionSystem[{{1}} -> {{2}}], MaxEvents -> 1] @ {{1}}]]
          ],
          Hold[GenerateMultihistory[HypergraphSubstitutionSystem[{{1}} -> {{2}}], MaxEvents -> 1] @ {{1}}],
          {message}],
        HoldAll
      ] @@@ Unevaluated @ {
        {SetReplace`PackageScope`$libSetReplaceAvailable, False, GenerateMultihistory::noLibSetReplace},
        {SetReplace`HypergraphSubstitutionSystem`PackagePrivate`cpp$hypergraphEvolve,
         LibraryFunctionError["LIBRARY_FUNCTION_ERROR", 6] &,
         GenerateMultihistory::hypergraphEvolutionFailed}},

      (* The same tokens and events as in WolframModel *)

      Function[{rules, init},
        {VerificationTest[
           KeyDrop[
             tokenEventData @
               GenerateSingleHistory[HypergraphSubstitutionSystem[rules], MaxEvents -> 30] @ init,
             "TerminationReason"],
           wolframModelData[rules, init, <|"MaxEvents" -> 30|>]],
         VerificationTest[
           KeyDrop[
             tokenEventData @ GenerateMultihistory[HypergraphSubstitutionSystem[rules], MaxGeneration -> 3] @ init,
             "TerminationReason"],
           wolframModelData[rules, init, 3, "EventSelectionFunction" -> "MultiwaySpacelike"]]}
      ] @@@ {
        {{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}}, {{1, 2}, {1, 3}}},
        {{{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}}, {{1, 2}, {2, 3}, {3, 1}}},
        {{{{1, 2}} -> {{1, 3}, {3, 2}}, {{1, 2}, {2, 3}} -> {{1, 3}}}, {{1, 1}, {1, 1}}},
        {{{1, 2, 2}} -> {{1, 2}, {2, 3, 3}, {1, 2, 2}}, {{1, 1, 1}}},
        {{{1, 2}, {3, 4}, {2, 3}} -> {{1, 4}, {2, 5}, {5, 3}, {3, 2}}, {{1, 2}, {2, 3}, {3, 4}, {3, 2}}}},

      (* The same events as in MultisetSubstitutionSystem with pattern rules. Unlike in WolframModel, inputs don't have
         to be connected. There are no new vertices, so that their names don't matter. *)
      BlockRandom[
        Table[
          With[{
              rules = Table[
                With[{input = randomHypergraph[2, 3]},
                  input -> Map[RandomChoice[Catenate[input]] &, randomHypergraph[2, 3], {2}]],
                RandomInteger[{1, 2}]],
              init = randomHypergraph[4, 3]},
            VerificationTest[
              eventContents @ GenerateMultihistory[HypergraphSubstitutionSystem[rules], MaxGeneration -> 2] @ init,
              eventContents @
                GenerateMultihistory[MultisetSubstitutionSystem[ToPatternRules[rules]], MaxGeneration -> 2] @ init]
          ],
          30],
        RandomSeeding -> 1],

      (* Conversion *)

      With[{
          rules = {{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}}},
          init = {{1, 2}, {1, 3}}},
        With[{multihistory = GenerateMultihistory[HypergraphSubstitutionSystem[rules], MaxGeneration -> 3] @ init}, {
          VerificationTest[SetReplaceObjectType[multihistory], SetReplaceType[HypergraphSubstitutionSystem, 0]],
          VerificationTest[
            SetReplaceTypeConvert[WolframModelEvolutionObject][multihistory][#],
            WolframModel[rules, init, 3, "EventSelectionFunction" -> "MultiwaySpacelike"][#]
          ] & /@ {"Rules", "AllEventsList", "AllEventsEdgesList"},
          VerificationTest[BinaryDeserialize @ BinarySerialize @ multihistory, multihistory]
        }]
      ]
    }
  |>
|>
