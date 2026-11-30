<|
  "AtomicStateSystem" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* This will not be necessary once we have properties. *)
      allExpressions[Multihistory[_, data_]] := Normal @ data["MultisetMultihistory"][[2]]["Expressions"];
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
        (* only valid patterns should be matched *)
        {x_String :> x <> "x", MaxEvents -> 2, 0, {}}},

      VerificationTest[allExpressions @ GenerateMultihistory[AtomicStateSystem[{1 -> 3, 2 -> 3, 0 -> 1, 0 -> 2}]][0],
                       {0, 1, 2, 3, 3}]
    }
  |>,
  "AtomicStateSystem Right-Hand Sides" -> <|
    "init" -> (
      (* In the reference, successors of a state are the elements of ReplaceList[state, rule]. *)
      referenceSuccessorEvents[rules_][state_] := Catenate @ MapIndexed[
        Function[{rule, ruleIndex}, {First @ ruleIndex, {state} -> {#}} & /@ ReplaceList[state, rule]], rules];
      referenceEvents[rule : _Rule | _RuleDelayed, init_, maxGeneration_] :=
        referenceEvents[{rule}, init, maxGeneration];
      referenceEvents[rules_List, init_, maxGeneration_] := Catenate @ Rest @ NestList[
        Catenate[referenceSuccessorEvents[rules] /@ #[[All, 2, 2, 1]]] &, {{0, {} -> {init}}}, maxGeneration];

      (* This will not be necessary once we have properties. *)
      allEvents[multihistory_] := With[{
          evolution = SetReplaceTypeConvert[WolframModelEvolutionObject][multihistory]},
        {#1, evolution["AllExpressions"][[#2[[1]]]] -> evolution["AllExpressions"][[#2[[2]]]]} & @@@
          evolution["AllEventsList"]];

      conditionalIncrement[n_] := n + 1 /; n < 2;
    ),
    "tests" -> {
      (* Right-hand sides should be evaluated the same way as in ReplaceList *)
      Function[{rules, init, maxGeneration},
          VerificationTest[
            Sort @ allEvents @ GenerateMultihistory[AtomicStateSystem[rules], MaxGeneration -> maxGeneration] @ init,
            Sort @ referenceEvents[rules, init, maxGeneration]]] @@@ {
        {n_ :> (n + 1 /; n < 2), 0, 3},
        {n_ /; n < 2 :> n + 1, 0, 3},
        {n_ :> Module[{z}, z = n + 1; z /; z < 3], 0, 4},
        {n_ :> With[{z = n + 1}, z /; z < 3], 0, 4},
        {n_ :> Block[{z = n + 1}, z /; z < 3], 0, 4},
        {n_ :> With[{z = n + 1}, With[{w = z}, w /; w < 3]], 0, 4},
        {n_ :> conditionalIncrement[n], 0, 3},
        {n_ -> (n + 1 /; n < 2), 0, 2},
        {{n_ :> (n + 1 /; n < 2), n_ :> (n + 10 /; n < 1)}, 0, 3},
        {h[a__, b__] :> (h[b, a] /; Length[{a}] == 1), h[1, 2, 3], 3},
        {n_ :> (Null; n + 1 /; n < 2), 0, 3},
        {n_ :> ((n + 1 /; n < 2) /; EvenQ[n]), 0, 3},
        {n_ :> If[n < 2, n + 1, n], 0, 3},
        {n_ :> Sequence[n, n], 0, 3},
        {n_ :> Unevaluated[n + 1], 0, 3},
        {n_ :> {n}, 0, 3},
        {n_ :> Condition[n + 1, n < 2], 0, 3},
        {n_ :> If[n < 2, n + 1, Nothing], 0, 3},
        {n_ :> Nothing, 0, 2},
        {n_ :> Sequence[], 0, 2},
        {n_ :> Sequence[n - 1, n + 1], 0, 2}},

      (* Each element of a Sequence is a separate successor state *)
      VerificationTest[
        allEvents @ GenerateMultihistory[AtomicStateSystem[n_ :> Sequence[n - 1, n + 1]], MaxGeneration -> 1] @ 0,
        {{1, {0} -> {-1}}, {1, {0} -> {1}}}],

      (* Nothing means there is no successor state, so there is no event *)
      VerificationTest[allEvents @ GenerateMultihistory[AtomicStateSystem[n_ :> If[n < 1, n + 1, Nothing]]] @ 0,
                       {{1, {0} -> {1}}}],

      (* Rules with conditions on the right-hand side should reach a fixed point *)
      VerificationTest[
        With[{
            evolution = SetReplaceTypeConvert[WolframModelEvolutionObject] @
              GenerateMultihistory[AtomicStateSystem[n_ :> (n + 1 /; n < 2)], MaxEvents -> 10] @ 0},
          {evolution["TerminationReason"], evolution["AllExpressions"]}],
        {"FixedPoint", {0, 1, 2}}],

      (* Right-hand sides should be evaluated once for each match *)
      VerificationTest[
        Block[{evaluationCount = 0},
          GenerateMultihistory[AtomicStateSystem[n_ :> (evaluationCount++; n + 1 /; n < 2)], MaxEvents -> 10] @ 0;
          evaluationCount],
        3]
    }
  |>,
  "AtomicStateSystem Conversions" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];

      atomicMultihistory = GenerateMultihistory[AtomicStateSystem[n_ :> (n + 1 /; n < 2)], MaxGeneration -> 3] @ 0;

      (* Version 0 objects contain a version 0 multiset multihistory with List applied to both sides of each rule. *)
      atomicMultihistoryVersion0 = Multihistory[
        SetReplaceType[AtomicStateSystem, 0],
        <|"Rules" -> (n_ :> n + 1),
          "MultisetMultihistory" -> Multihistory[
            SetReplaceType[MultisetSubstitutionSystem, 0],
            KeyDrop[
              Last @ GenerateMultihistory[
                MultisetSubstitutionSystem[{n_} :> {n + 1}], MaxGeneration -> 2, MaxEventInputs -> 1] @ {0},
              "OutputFunction"]]|>];
    ),
    "tests" -> {
      VerificationTest[SetReplaceObjectType @ atomicMultihistory, SetReplaceType[AtomicStateSystem, 1]],

      (* Original rules should be used in the evolution object *)
      VerificationTest[SetReplaceTypeConvert[WolframModelEvolutionObject][atomicMultihistory]["Rules"],
                       n_ :> (n + 1 /; n < 2)],
      VerificationTest[SetReplaceTypeConvert[WolframModelEvolutionObject][atomicMultihistory]["AllExpressions"],
                       {0, 1, 2}],

      (* Multiset rules are not valid without "OutputFunction", so they cannot be converted to an evolution object *)
      VerificationTest[
        SetReplaceObjectType @ SetReplaceTypeConvert[MultisetSubstitutionSystem] @ atomicMultihistory,
        SetReplaceType[MultisetSubstitutionSystem, 1]],
      VerificationTest[
        Lookup[
          Last[SetReplaceTypeConvert[MultisetSubstitutionSystem] @ atomicMultihistory], {"Rules", "OutputFunction"}],
        {{{n_} :> (n + 1 /; n < 2)}, List}],
      With[{multisetMultihistory = SetReplaceTypeConvert[MultisetSubstitutionSystem] @ atomicMultihistory},
        testUnevaluated[SetReplaceTypeConvert[WolframModelEvolutionObject] @ multisetMultihistory,
                        SetReplaceTypeConvert::unrepresentableOutputFunction]],

      (* Version 0 *)
      VerificationTest[SetReplaceTypeConvert[WolframModelEvolutionObject][atomicMultihistoryVersion0]["Rules"],
                       {{n_} :> {n + 1}}],
      VerificationTest[
        SetReplaceTypeConvert[WolframModelEvolutionObject][atomicMultihistoryVersion0]["AllExpressions"], {0, 1, 2}],
      VerificationTest[
        SetReplaceObjectType @ SetReplaceTypeConvert[MultisetSubstitutionSystem] @ atomicMultihistoryVersion0,
        SetReplaceType[MultisetSubstitutionSystem, 1]],
      VerificationTest[
        Last[SetReplaceTypeConvert[MultisetSubstitutionSystem] @ atomicMultihistoryVersion0]["OutputFunction"],
        Identity]
    }
  |>
|>
