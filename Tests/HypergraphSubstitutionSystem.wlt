<|
  "HypergraphSubstitutionSystem" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* This will not be necessary once we have properties. *)
      historyLists[Multihistory[_, data_]] := Normal /@ KeyDrop[data, "Rules"];

      $binaryTreeRule = {{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}};
      $multiwayOptions = Sequence[
        "EventSelectionFunction" -> "MultiwaySpacelike",
        "EventOrderingFunction" -> {"OldestEdge", "RuleOrdering", "RuleIndex"}];
    ),
    "tests" -> With[{binaryTreeRule = $binaryTreeRule, multiwayOptions = $multiwayOptions}, {
      (* Symbol Leak *)
      testSymbolLeak[
        GenerateMultihistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxGeneration -> 3] @ {{1, 2}, {1, 3}}],

      (* Rules *)
      testUnevaluated[GenerateMultihistory[HypergraphSubstitutionSystem[##2]][{{1, 2}}], {#}] & @@@ {
        {HypergraphSubstitutionSystem::argx},
        {HypergraphSubstitutionSystem::argx, {{1, 2}} -> {{1, 2}}, {{1, 2}} -> {{1, 2}}},
        {GenerateMultihistory::invalidHypergraphRules, 1},
        {GenerateMultihistory::invalidHypergraphRules, {1, 2} -> {{1, 2}}},
        {GenerateMultihistory::invalidHypergraphRules, {{1, 2}} -> {1, 2}},
        {GenerateMultihistory::invalidHypergraphRules, {{a_, b_}} :> {{b, a}}},
        {GenerateMultihistory::invalidHypergraphRules, {{{1, 2}} -> {{1, 2}}, 1}}},

      (* libSetReplace cannot match inputs that are empty or not connected, and used to return a part of the events. *)
      testUnevaluated[GenerateMultihistory[HypergraphSubstitutionSystem[#], MaxGeneration -> 2][{{1, 2}, {2, 3}}],
                      {GenerateMultihistory::ruleInputNotConnected}] & /@ {
        {} -> {{1}},
        {{1}, {2}} -> {{1, 2}},
        {{1, 2}, {}} -> {{1, 2}},
        {{1, 2}, {2, 3}, {4, 5}} -> {{1, 5}},
        {{{3, 2}} -> {{2, 2}, {3, 2}}, {{3, 3}, {1}} -> {{4, 3}}}},

      testUnevaluated[
        GenerateSingleHistory[HypergraphSubstitutionSystem[{{1}, {2}} -> {{1, 2}}], MaxGeneration -> 2][{{1}, {2}}],
        {GenerateSingleHistory::ruleInputNotConnected}],

      (* Init *)
      testUnevaluated[GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}} -> {{2, 1}}]][#],
                      {GenerateMultihistory::argNotInit}] & /@ {1, {1, 2}, {{1, 2}, 3}},

      (* Parameters *)
      testUnevaluated[
          GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}} -> {{2, 1}}], #][{{1, 2}}], {#2}] & @@@ {
        {MaxGeneration -> -1, GenerateMultihistory::invalidParameter},
        {MaxEvents -> x, GenerateMultihistory::invalidParameter},
        {MinEventInputs -> 1, GenerateMultihistory::unknownParameter}},

      VerificationTest[
        SetReplaceSystemParameters[HypergraphSubstitutionSystem],
        {MaxGeneration, MaxDestroyerEvents, MaxEvents, TokenDeduplication}],

      (* Evaluation *)

      VerificationTest[
        historyLists @ GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 3}}]] @
          {{1, 2}, {2, 3}, {3, 4}},
        <|"TerminationReason" -> "Complete",
          "Expressions" -> {{1, 2}, {2, 3}, {3, 4}, {1, 3}, {2, 4}, {1, 4}, {1, 4}},
          "EventRuleIndices" -> {0, 1, 1, 1, 1},
          "EventInputs" -> {{}, {1, 2}, {2, 3}, {1, 5}, {4, 3}},
          "EventOutputs" -> {{1, 2, 3}, {4}, {5}, {6}, {7}},
          "EventGenerations" -> {0, 1, 1, 2, 2},
          (* No matches are left, so the generation after the last one is described as well. *)
          "MaxGeneration" -> 3,
          "MaxDestroyerEvents" -> Infinity|>],

      VerificationTest[
        (GenerateMultihistory[HypergraphSubstitutionSystem[#]] @ {{1, 2}, {2, 3}} &) /@
          {{{1, 2}, {2, 3}} -> {{1, 3}}, {{{1, 2}, {2, 3}} -> {{1, 3}}}},
        {_, _} ? (Apply[SameQ]),
        SameTest -> MatchQ],

      (* The same events as in the multiway WolframModel *)
      Function[{rules, init, generations},
        VerificationTest[
          KeyTake[
            historyLists[
              GenerateMultihistory[HypergraphSubstitutionSystem[rules], MaxGeneration -> generations] @ init],
            {"Expressions", "EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations", "MaxGeneration"}],
          With[{evolution = WolframModel[rules, init, <|"MaxGenerations" -> generations|>, multiwayOptions]},
            <|"Expressions" -> evolution["AllEventsEdgesList"],
              "EventRuleIndices" -> evolution["AllEventsRuleIndices", "IncludeBoundaryEvents" -> "Initial"],
              "EventInputs" -> Prepend[evolution["AllEventsList"][[All, 2, 1]], {}],
              "EventOutputs" -> Prepend[evolution["AllEventsList"][[All, 2, 2]], Range[Length[init]]],
              "EventGenerations" -> evolution["AllEventsGenerationsList", "IncludeBoundaryEvents" -> "Initial"],
              "MaxGeneration" -> generations|>]]
      ] @@@ {
        {binaryTreeRule, {{1, 2}, {1, 3}}, 4},
        {{{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}}, {{1, 2}, {2, 3}, {3, 1}}, 3},
        {{{{1, 2}} -> {{1, 3}, {3, 2}}, {{1, 2}, {2, 3}} -> {{1, 3}}}, {{1, 1}, {1, 1}}, 3},
        {{{1, 2, 2}} -> {{1, 2}, {2, 3, 3}}, {{1, 1, 1}}, 4},
        {{{1}} -> {{1}, {2, 2}}, {{1}}, 4},
        (* The first two hyperedges of the input are only connected through the third one. *)
        {{{1, 2}, {3, 4}, {2, 3}} -> {{1, 4}, {2, 5}, {5, 3}, {3, 2}}, {{1, 2}, {2, 3}, {3, 4}, {3, 2}}, 3}},

      (* A single hyperedge is a connected input even if it has no vertices. *)
      VerificationTest[
        KeyTake[
          historyLists[
            GenerateMultihistory[HypergraphSubstitutionSystem[{{}} -> {{}, {1}}], MaxGeneration -> 2] @ {{}}],
          {"TerminationReason", "Expressions", "EventInputs", "EventOutputs"}],
        <|"TerminationReason" -> "Complete",
          "Expressions" -> {{}, {}, {1}, {}, {2}},
          "EventInputs" -> {{}, {1}, {2}},
          "EventOutputs" -> {{1}, {2, 3}, {4, 5}}|>],

      (* Any expressions can be the vertices of a rule, including patterns and lists. *)
      VerificationTest[
        historyLists[
          GenerateMultihistory[HypergraphSubstitutionSystem[{{x_, {y}}, {{y}, _}} -> {{x_, z}, {z, _}}],
                               MaxGeneration -> 3] @ {{1, 2}, {2, 3}, {3, 4}}],
        historyLists[
          GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}}],
                               MaxGeneration -> 3] @ {{1, 2}, {2, 3}, {3, 4}}]],

      (* Created vertices are named with the integers after the largest integer of the initial state. *)
      VerificationTest[
        Normal @ Last[GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}} -> {{1, 3}, {3, 2}}],
                                           MaxGeneration -> 2] @ #]["Expressions"],
        #2] & @@@ {
        {{{1, 2}}, {{1, 2}, {1, 3}, {3, 2}, {1, 4}, {4, 3}, {3, 5}, {5, 2}}},
        {{{a, 7}}, {{a, 7}, {a, 8}, {8, 7}, {a, 9}, {9, 8}, {8, 10}, {10, 7}}},
        {{{a, "b"}}, {{a, "b"}, {a, 1}, {1, "b"}, {a, 2}, {2, 1}, {1, 3}, {3, "b"}}}},

      (* Limits *)

      VerificationTest[
        KeyTake[
          historyLists @ GenerateMultihistory[HypergraphSubstitutionSystem[binaryTreeRule], #] @ {{1, 2}, {1, 3}},
          {"TerminationReason", "EventGenerations", "MaxGeneration", "MaxDestroyerEvents"}],
        #2] & @@@ {
        {{MaxGeneration -> 1},
         <|"TerminationReason" -> "Complete", "EventGenerations" -> {0, 1, 1}, "MaxGeneration" -> 1,
           "MaxDestroyerEvents" -> Infinity|>},
        {{MaxGeneration -> 1.9},
         <|"TerminationReason" -> "Complete", "EventGenerations" -> {0, 1, 1}, "MaxGeneration" -> 1,
           "MaxDestroyerEvents" -> Infinity|>},
        {{MaxGeneration -> 0},
         <|"TerminationReason" -> "Complete", "EventGenerations" -> {0}, "MaxGeneration" -> 0,
           "MaxDestroyerEvents" -> Infinity|>},
        {{MaxEvents -> 3},
         <|"TerminationReason" -> "MaxEvents", "EventGenerations" -> {0, 1, 1, 2}, "MaxGeneration" -> 3,
           "MaxDestroyerEvents" -> Infinity|>},
        {{MaxEvents -> 0},
         <|"TerminationReason" -> "MaxEvents", "EventGenerations" -> {0}, "MaxGeneration" -> 1,
           "MaxDestroyerEvents" -> Infinity|>},
        {{MaxDestroyerEvents -> 1, MaxGeneration -> 2},
         <|"TerminationReason" -> "Complete", "EventGenerations" -> {0, 1, 2}, "MaxGeneration" -> 2,
           "MaxDestroyerEvents" -> 1|>}},

      VerificationTest[
        GenerateSingleHistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxGeneration -> 3] @ {{1, 2}, {1, 3}},
        GenerateMultihistory[
            HypergraphSubstitutionSystem[binaryTreeRule], MaxGeneration -> 3, MaxDestroyerEvents -> 1] @
          {{1, 2}, {1, 3}}],

      (* The multihistory is made of expressions, so it can be saved and used in another kernel. *)
      With[{
          multihistory = GenerateMultihistory[HypergraphSubstitutionSystem[binaryTreeRule], MaxGeneration -> 3] @
            {{1, 2}, {1, 3}}}, {
        VerificationTest[ToExpression @ ToString[multihistory, InputForm], multihistory],
        (* Deserialized data structures are not the same expressions, but they have the same contents. *)
        VerificationTest[
          {SetReplaceObjectType[#], historyLists[#], EdgeList @ TokenEventGraph[#]} & @
            BinaryDeserialize @ BinarySerialize[multihistory],
          {SetReplaceObjectType[#], historyLists[#], EdgeList @ TokenEventGraph[#]} & @ multihistory],
        VerificationTest[FreeQ[multihistory, _LibraryFunction | _ ? ManagedLibraryExpressionQ]],

        (* Type conversions *)

        VerificationTest[SetReplaceObjectType[multihistory], SetReplaceType[HypergraphSubstitutionSystem, 0]],

        VerificationTest[
          (#["AllEventsList"] &) @ SetReplaceTypeConvert[WolframModelEvolutionObject] @ multihistory,
          WolframModel[binaryTreeRule, {{1, 2}, {1, 3}}, <|"MaxGenerations" -> 3|>, "AllEventsList", multiwayOptions]],

        VerificationTest[
          (#["Rules"] &) @ SetReplaceTypeConvert[WolframModelEvolutionObject] @ multihistory, {binaryTreeRule}],

        VerificationTest[
          KeyDrop[Normal /@ Last @ SetReplaceTypeConvert[MultisetSubstitutionSystem] @ multihistory, "Rules"],
          KeyDrop[historyLists[multihistory], {"MaxGeneration", "MaxDestroyerEvents"}]],

        (* The rules of the converted multihistory make the same events up to the names of the created vertices. *)
        VerificationTest[
          KeyDrop[
            Normal /@ Last[
              GenerateMultihistory[
                  MultisetSubstitutionSystem[Last[SetReplaceTypeConvert[MultisetSubstitutionSystem] @ multihistory][
                    "Rules"]],
                  MaxGeneration -> 3] @
                {{1, 2}, {1, 3}}][[{"EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations"}]],
            {}],
          KeyTake[historyLists[multihistory], {"EventRuleIndices", "EventInputs", "EventOutputs", "EventGenerations"}]],

        (* Properties of multiset multihistories are available through the conversion. *)
        VerificationTest[
          VertexCount @ TokenEventGraph @ multihistory,
          Last[multihistory]["Expressions"]["Length"] + Last[multihistory]["EventInputs"]["Length"] - 1]
      }]
    }]
  |>
|>
