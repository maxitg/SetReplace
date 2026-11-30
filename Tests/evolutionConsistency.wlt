<|
  "evolutionConsistency" -> <|
    "tests" -> (
      (* Assign variables that ToPatternRules would use to confuse setSubstitutionSystem as much as possible. *)
      v1 = v2 = v3 = v4 = v5 = 1;

      consistentQ = Function[{evolution},
        AcyclicGraphQ[evolution["CausalGraph"]] &&
        LoopFreeGraphQ[evolution["CausalGraph"]] &&
        VertexCount[evolution["CausalGraph"]] === evolution["EventsCount"]];

      (* rule, init, global-spacelike low-level events, global-spacelike symbolic events, multiway low-level events *)
      (* Step limits are derived from evolutions with these numbers of events, so they do not depend on the speed or
         load of the machine. Systems that only run with Method -> "Symbolic" have None instead of low-level counts. *)
      $systems = {
        {{{{0, 1}} -> {{0, 2}, {2, 1}}}, {{0, 1}}, 1000, 100, 1000},
        {{{{1}} -> {{1}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{2}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{2}, {1, 2}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{1}, {2}, {1, 1}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{1}, {2}, {1, 2}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{1}, {2}, {1, 3}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{2}, {2}, {1, 2}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{2}, {3}, {1, 2}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{2}, {3}, {1, 2, 4}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{2}, {2}, {2}, {1, 2}}}, {{1}}, 1000, 100, 1000},
        {{{{1}} -> {{2}, {1, 2}}}, {{1}, {1}, {1}}, 1000, 100, 1000},
        {{{{1, 2}} -> {{1, 3}, {2, 3}}}, {{1, 1}}, 1000, 100, 1000},
        {{{{0, 1}, {0, 2}, {0, 3}} -> {{4, 5}, {5, 4}, {4, 6}, {6, 4}, {5, 6}, {6, 5}, {4, 1}, {5, 2}, {6, 3}}},
         {{0, 1}, {0, 2}, {0, 3}}, 50, 50, 120},
        {{{{0, 1}, {0, 2}, {0, 3}} -> {{4, 5}, {5, 4}, {4, 6}, {6, 4}, {5, 6}, {6, 5}, {4, 1}, {5, 2}, {6, 3}}},
         {{0, 0}, {0, 0}, {0, 0}}, 50, 50, 120},
        {{{{0, 1}, {0, 2}, {0, 3}} ->
            {{4, 5}, {5, 4}, {4, 6}, {6, 4}, {5, 6}, {6, 5}, {4, 1}, {5, 2}, {6, 3}, {1, 6}, {3, 4}}},
         {{0, 1}, {0, 2}, {0, 3}}, 30, 30, 7},
        {{{{0, 1}, {0, 2}, {0, 3}} ->
            {{4, 5}, {5, 4}, {4, 6}, {6, 4}, {5, 6}, {6, 5}, {4, 1}, {5, 2}, {6, 3}, {1, 6}, {3, 4}}},
         {{0, 0}, {0, 0}, {0, 0}}, 30, 30, 7},
        {{{{1, 2}, {1, 3}, {1, 4}} -> {{2, 3}, {2, 4}, {3, 3}, {3, 5}, {4, 5}}}, {{1, 1}, {1, 1}, {1, 1}}, 50, 30, 7},
        {{{{1, 2, 3}, {4, 5, 6}, {1, 4}, {4, 1}} ->
            {{2, 7, 8}, {3, 9, 10}, {5, 11, 12}, {6, 13, 14}, {7, 11}, {8, 10}, {9, 13}, {10, 8}, {11, 7}, {12, 14},
             {13, 9}, {14, 12}}},
         {{1, 2, 3}, {4, 5, 6}, {1, 4}, {2, 5}, {3, 6}, {4, 1}, {5, 2}, {6, 3}}, 300, 8, 100},
        {{{{1, 2, 2}, {3, 4, 2}} -> {{2, 5, 5}, {5, 3, 2}, {5, 4, 6}, {7, 4, 5}}}, {{1, 1, 1}, {1, 1, 1}},
         1000, 30, 100},
        {{{{1, 1, 2}} -> {{3, 2, 2}, {3, 3, 3}, {3, 3, 4}}}, {{1, 1, 1}}, 2000, 100, 1000},
        {{{{1, 2}, {1, 3}, {1, 4}} -> {{2, 3}, {3, 4}, {4, 5}, {5, 2}, {5, 4}}}, {{1, 1}, {1, 1}, {1, 1}}, 10, 20, 7},
        {{{{1, 2, 1}, {3, 4, 5}} -> {{2, 6, 2}, {5, 7, 6}, {3, 1, 5}}}, {{1, 1, 1}, {1, 1, 1}}, None, 50, None},
        {{{{1, 1, 2}} -> {{2, 2, 1}, {2, 3, 2}, {1, 2, 3}}, {{1, 2, 1}, {3, 4, 2}} -> {{4, 3, 2}}}, {{1, 1, 1}},
         500, 100, 50},
        {<|"PatternRules" -> {a_, b_} :> a + b|>, {1, 2, 5, 3, 6}, None, 100, None},
        {<|"PatternRules" -> {a_, b_} /; EvenQ[a + b] :> a + b|>, Range[10], None, 100, None}
      };

      $features = <|
        "VertexNamingFunction" -> {Automatic, None, All},
        "IncludePartialGenerations" -> {True, False},
        "EventSelectionFunction" -> {"GlobalSpacelike", "MultiwaySpacelike", None},
        "EventOrderingFunction" -> {Automatic, "NewestEdge", "OldestEdge", "Random",
                                    {"NewestEdge", "RuleIndex"},
                                    {"NewestEdge", "RuleOrdering", "RuleIndex"}},
        "EventDeduplication" -> {None, "SameInputSetIsomorphicOutputs"},
        "Seed" -> Range[1534, 1536],
        "StepLimiter" -> {"MaxEvents", "MaxGenerations", "MaxEdges", "MaxVertices", "MaxVertexDegree"},
        "Method" -> {Automatic, "Symbolic"},
        "TimeConstraint" -> {Infinity, 0.05}
      |>;

      $featureCombinations = {{"VertexNamingFunction", "EventSelectionFunction"},
                              {"IncludePartialGenerations", "EventSelectionFunction"},
                              {"EventOrderingFunction", "EventSelectionFunction"},
                              {"EventOrderingFunction", "EventDeduplication"},
                              {"EventSelectionFunction", "EventDeduplication"},
                              {"Seed", "EventOrderingFunction"},
                              {"StepLimiter", "EventSelectionFunction"},
                              {"StepLimiter", "Method"},
                              {"Method", "TimeConstraint"}};

      $featureValueCombinations = Union[Catenate[Function[{featuresToTest}, Module[{
          defaultValueFeatures, enumeratedValueFeatures, featureValueLists},
        defaultValueFeatures = #[[{1}]] & /@ $features;
        enumeratedValueFeatures = Association[Thread[featuresToTest -> $features /@ featuresToTest]];
        featureValueLists = Join[defaultValueFeatures, enumeratedValueFeatures];
        Association[Thread[Keys[featureValueLists] -> #]] & /@ Tuples[Values[featureValueLists]]
      ]] /@ $featureCombinations]];

      $systemsWithOptions = Join[
        <|"Rule" -> #[[1, 1]],
          "Init" -> #[[1, 2]],
          "CalibrationEventsCounts" -> <|"LowLevel" -> #[[1, 3]], "Symbolic" -> #[[1, 4]], "Multiway" -> #[[1, 5]]|>|>,
        #[[2]]] & /@ Tuples[{$systems, $featureValueCombinations}];

      nothingIfSmaller[value_, min_] := If[value < min, Nothing, value];

      $systemsWithSteps = ParallelMap[Module[{calibrationEventsCount, calibrationEvolution, stepLimitValue},
        If[#EventSelectionFunction =!= "GlobalSpacelike" && !MatchQ[#StepLimiter, "MaxEvents" | "MaxGenerations"] ||
           #Method === Automatic && (AssociationQ[#Rule] ||
             !AllTrue[Replace[#Rule, {r_Rule :> {r}}], SetReplace`PackageScope`connectedHypergraphQ[#[[1]]] &]) ||
           #StepLimiter === "MaxVertexDegree" && AssociationQ[#Rule],
          Nothing
        ,
        (* else, the system can be evaluated *)
          calibrationEventsCount = #CalibrationEventsCounts[Which[
            #EventSelectionFunction =!= "GlobalSpacelike", "Multiway",
            #Method === "Symbolic", "Symbolic",
            True, "LowLevel"]];
          SeedRandom[#Seed];
          calibrationEvolution = WolframModel[#Rule,
                                              #Init,
                                              <|"MaxEvents" -> calibrationEventsCount|>,
                                              "VertexNamingFunction" -> #VertexNamingFunction,
                                              "IncludePartialGenerations" -> #IncludePartialGenerations,
                                              "EventSelectionFunction" -> #EventSelectionFunction,
                                              "EventOrderingFunction" -> #EventOrderingFunction,
                                              "EventDeduplication" -> #EventDeduplication,
                                              Method -> #Method];
          stepLimitValue = Switch[#StepLimiter,
            (* With "IncludePartialGenerations" -> False, the test also drops the incomplete last generation. *)
            "MaxEvents", calibrationEventsCount,
            (* One generation less than the calibration evolution completed, but at least the first generation. *)
            "MaxGenerations", With[{generations = calibrationEvolution["CompleteGenerationsCount"]},
              nothingIfSmaller[If[generations == 1, 1, generations - 1], 0]],
            "MaxEdges", nothingIfSmaller[calibrationEvolution["FinalEdgeCount"] - 1, Length[#Init]],
            "MaxVertices", nothingIfSmaller[
              calibrationEvolution["FinalDistinctElementsCount"] - 1, CountDistinct[Cases[#Init, _ ? AtomQ, All]]],
            "MaxVertexDegree", nothingIfSmaller @@ (
              Max[Counts[Catenate[Union /@ #]]] + #2 & @@@ {{calibrationEvolution["FinalState"], -1}, {#Init, 0}})
          ];
          If[stepLimitValue === Nothing,
            Nothing
          , (* else, we got a new system to run *)
            (* Time-constrained evolutions run until the time constraint stops them (unless they reach a fixed point),
               so that they test aborted evolutions. *)
            Join[#, <|"StepLimit" -> If[#TimeConstraint == Infinity, <|#StepLimiter -> stepLimitValue|>, Infinity]|>]
          ]
        ]
      ] &, $systemsWithOptions];

      $systemsWithNoTimeConstraint = Select[#TimeConstraint == Infinity &][$systemsWithSteps];
      $systemPairsWithDifferentMethods =
        Values[Select[Length[#] >= 2 &][GroupBy[$systemsWithNoTimeConstraint, KeyDrop[#, {"StepLimit", "Method"}] &]]];
      $methodComparisonSystems =
        Join[KeyDrop[#[[1]], {"Method", "StepLimit"}], <|"StepLimit" -> Merge[#[[All, Key["StepLimit"]]], Min]|>] & /@
          $systemPairsWithDifferentMethods;

      {
        VerificationTest[
          SeedRandom[#Seed];
          consistentQ[WolframModel[#Rule,
                                   #Init,
                                   #StepLimit,
                                   "VertexNamingFunction" -> #VertexNamingFunction,
                                   "IncludePartialGenerations" -> #IncludePartialGenerations,
                                   "EventSelectionFunction" -> #EventSelectionFunction,
                                   "EventOrderingFunction" -> #EventOrderingFunction,
                                   "EventDeduplication" -> #EventDeduplication,
                                   Method -> #Method,
                                   TimeConstraint -> #TimeConstraint]]
        ] & /@ $systemsWithSteps,

        (* This rule never terminates, so its time-constrained evolutions must stop at the time constraint. *)
        VerificationTest[
          SeedRandom[#Seed];
          WolframModel[#Rule,
                       #Init,
                       #StepLimit,
                       "VertexNamingFunction" -> #VertexNamingFunction,
                       "IncludePartialGenerations" -> #IncludePartialGenerations,
                       "EventSelectionFunction" -> #EventSelectionFunction,
                       "EventOrderingFunction" -> #EventOrderingFunction,
                       "EventDeduplication" -> #EventDeduplication,
                       Method -> #Method,
                       TimeConstraint -> #TimeConstraint]["TerminationReason"],
          "TimeConstraint"
        ] & /@ Select[$systemsWithSteps, #Rule === {{{1}} -> {{1}}} && #TimeConstraint != Infinity &],

        VerificationTest[
          SeedRandom[#Seed];
          WolframModel[#Rule,
                       #Init,
                       #StepLimit,
                       "VertexNamingFunction" -> #VertexNamingFunction,
                       "IncludePartialGenerations" -> #IncludePartialGenerations,
                       "EventSelectionFunction" -> #EventSelectionFunction,
                       "EventOrderingFunction" -> #EventOrderingFunction,
                       "EventDeduplication" -> #EventDeduplication,
                       Method -> "Symbolic"],
          SeedRandom[#Seed];
          WolframModel[#Rule,
                       #Init,
                       #StepLimit,
                       "VertexNamingFunction" -> #VertexNamingFunction,
                       "IncludePartialGenerations" -> #IncludePartialGenerations,
                       "EventSelectionFunction" -> #EventSelectionFunction,
                       "EventOrderingFunction" -> #EventOrderingFunction,
                       "EventDeduplication" -> #EventDeduplication,
                       Method -> "LowLevel"]
        ] & /@ $methodComparisonSystems
      }
    )
  |>
|>
