<|
  "AtomicStateSystem" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* This will not be necessary once we have properties. *)
      allExpressions[multihistory_Multihistory] :=
        Last[SetReplaceTypeConvert[TokenEventSystem] @ multihistory]["Tokens"];
    ),
    "tests" -> {
      (* Symbol Leak *)
      testSymbolLeak[GenerateMultihistory[AtomicStateSystem[a_ :> a + 1], MaxEvents -> 5][0]],

      (* Rules *)
      testUnevaluated[GenerateMultihistory[AtomicStateSystem[##2]][1], {#}] & @@@ {
        {AtomicStateSystem::argx},
        {AtomicStateSystem::argx, 1, 2},
        {GenerateMultihistory::invalidAtomicStateRules, 1}},

      (* Parameters *)
      testUnevaluated[GenerateMultihistory[AtomicStateSystem[1 -> 2], MaxGeneration -> -1][1],
                      {GenerateMultihistory::invalidParameter}],

      Function[{rules, parameters, init, expectedCreatedExpressions},
          VerificationTest[allExpressions @ GenerateMultihistory[AtomicStateSystem[rules], parameters] @ init,
                           Join[{init}, expectedCreatedExpressions],
                           SameTest -> MatchQ]] @@@ {
        {1 -> 1, MaxEvents -> 1, 1, {1}},
        {1 -> 2, MaxEvents -> 1, 1, {2}},
        {1 -> 2, MaxGeneration -> 1, 1, {2}},
        {2 :> 5, MaxGeneration -> 1, 2, {5}},
        {{2 -> 5, 2 :> 6}, MaxGeneration -> 1, 2, {5, 6}},
        {{2 :> 3, 3 :> 4}, MaxGeneration -> 2, 2, {3, 4}},
        {x_ :> x + 1, MaxGeneration -> 2, 2, {3, 4}},
        {{x_ :> x - 1, x_ :> x + 1}, MaxGeneration -> 2, 0, {-1, 1, -2, 0, 0, 2}},
        {{x_ ? EvenQ :> x - 1, x_ ? OddQ :> x + 1}, MaxGeneration -> 2, 0, {-1, 0}},
        (* Conditions on right-hand sides *)
        {x_ :> (x + 1 /; x < 2), {}, 0, {1, 2}},
        {x_ :> Module[{y = x + 1}, y /; y < 3], {}, 0, {1, 2}},
        (* All ways to match a state *)
        {{x__, y__} :> {{x}, y}, MaxGeneration -> 1, {1, 2, 3}, {{{1}, 2, 3}, {{1, 2}, 3}}},
        {x_ + y_ :> x, MaxGeneration -> 1, a + b, {a, b}},
        (* A sequence pattern can only match the state itself. *)
        {x__ :> f[x], MaxGeneration -> 1, 1, {f[1]}},
        (* only valid patterns should be matched *)
        {x_String :> x <> "x", MaxEvents -> 2, 0, {}}},

      (* Messages *)
      testUnevaluated[GenerateMultihistory[AtomicStateSystem[x_ :> 1 / x], MaxEvents -> 1][0],
                      {Power::infy, GenerateMultihistory::ruleInstantiationMessage}],

      VerificationTest[allExpressions @ GenerateMultihistory[AtomicStateSystem[{1 -> 3, 2 -> 3, 0 -> 1, 0 -> 2}]][0],
                       {0, 1, 2, 3, 3}],

      (* Only one of the ways to match a state is used in a single history. *)
      VerificationTest[allExpressions @ GenerateSingleHistory[AtomicStateSystem[x_ + y_ :> x]][a + b], {a + b, a}],

      VerificationTest[allExpressions @ GenerateMultihistory[AtomicStateSystem[{}]][0], {0}],

      VerificationTest[
        Block[{SetReplace`PackageScope`$libSetReplaceAvailable = False},
          Hold[Evaluate[GenerateMultihistory[AtomicStateSystem[1 -> 2], MaxEvents -> 1] @ 1]]
        ],
        Hold[GenerateMultihistory[AtomicStateSystem[1 -> 2], MaxEvents -> 1] @ 1],
        {GenerateMultihistory::noLibSetReplace}]
    }
  |>
|>
