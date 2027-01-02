<|
  "Multiset System API" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];
    ),
    "tests" -> {
      (* Symbol Leak *)
      testSymbolLeak[GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}]] @ {1, 2, 3}],

      (* Rules *)
      testUnevaluated[GenerateMultihistory[MultisetSubstitutionSystem[##2]][{1}], {#}] & @@@ {
        {MultisetSubstitutionSystem::argx},
        {MultisetSubstitutionSystem::argx, 1, 2},
        {GenerateMultihistory::invalidMultisetRules, 1},
        {GenerateMultihistory::ruleOutputNotList, {1} -> 2}},

      (* Init *)
      testUnevaluated[
        GenerateMultihistory[MultisetSubstitutionSystem[{1} -> {2}]][1], {GenerateMultihistory::argNotInit}],

      (* Parameters *)
      testUnevaluated[GenerateMultihistory[MultisetSubstitutionSystem[{1} -> {2}], # -> -1] @ {1},
                      {GenerateMultihistory::invalidParameter}] & /@
        {MaxGeneration, MaxDestroyerEvents, MinEventInputs, MaxEventInputs, MaxEvents}
    }
  |>,
  "Multiset System Rules" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* These will not be necessary once we have properties. *)
      tokenEventData[multihistory_Multihistory] := Last @ SetReplaceTypeConvert[TokenEventSystem] @ multihistory;
      allExpressions[multihistory_Multihistory] := tokenEventData[multihistory]["Tokens"];
      eventCount[multihistory_Multihistory] := Length[tokenEventData[multihistory]["EventRuleIndices"]] - 1;
      lastEventGeneration[multihistory_Multihistory] := Last @ tokenEventData[multihistory]["EventGenerations"];
    ),
    "tests" -> {
      Function[{rules, parameters, init, expectedCreatedExpressions},
          VerificationTest[allExpressions @ GenerateMultihistory[MultisetSubstitutionSystem[rules], parameters] @ init,
                           Join[init, expectedCreatedExpressions],
                           SameTest -> MatchQ]] @@@
        {{{1} -> {1}, MaxEvents -> 1, {1}, {1}},
         (* 1 does not match any lists, {1} should be used for matching a single 1 as an expression *)
         {1 -> 2, MaxEvents -> 1, {1, 2, 3}, {}},
         {{1} -> {2}, MaxGeneration -> 1, {1, 2, 3}, {2}},
         {{2} -> {5}, MaxGeneration -> 1, {1, 2, 3}, {5}},
         {{2} :> {5}, MaxGeneration -> 1, {1, 2, 3}, {5}},
         {{{2} :> {5}, {3} :> {6}}, MaxGeneration -> 1, {1, 2, 3}, {5, 6}},
         {{{2} -> {5}, {3} :> {6}}, MaxGeneration -> 1, {1, 2, 3}, {5, 6}},
         {{{2} -> {5}, {3} :> {6}}, MaxGeneration -> 2, {1, 2, 3}, {5, 6}},
         {{3, 2} -> {5}, MaxGeneration -> 1, {1, 2, 3}, {5}},
         {{4} -> {5}, MaxGeneration -> 1, {1, 2, 3}, {}},
         {{{1}} :> {}, MaxGeneration -> 1, {{1}}, {}},
         {{{1}, {2}} :> {{3}}, MaxGeneration -> 1, {{1}, {2}}, {{3}}},
         {{{1}, {2}} :> {{3}}, MaxGeneration -> 1, {{2}, {1}}, {{3}}},
         {{x_List ? (Length[#] == 3 &), y_List ? (Length[#] == 6 &)} :> {x, y, Join[x, y]},
          {MaxGeneration -> 2, MaxEventInputs -> 6},
          {"This" -> "that", {2, 3, 4}, {2, 5}, {1, 2, 3, 4, 5, 6}},
          {{2, 3, 4}, {1, 2, 3, 4, 5, 6}, {2, 3, 4, 1, 2, 3, 4, 5, 6}, {2, 3, 4}, {1, 2, 3, 4, 5, 6},
           {2, 3, 4, 1, 2, 3, 4, 5, 6}}},
         {{x_List /; (Length[x] == 3), y_List /; (Length[y] == 6)} :> {x, y, Join[x, y]},
          {MaxGeneration -> 2, MaxEventInputs -> 6},
          {"This" -> "that", {2, 3, 4}, {2, 5}, {1, 2, 3, 4, 5, 6}},
          {{2, 3, 4}, {1, 2, 3, 4, 5, 6}, {2, 3, 4, 1, 2, 3, 4, 5, 6}, {2, 3, 4}, {1, 2, 3, 4, 5, 6},
           {2, 3, 4, 1, 2, 3, 4, 5, 6}}},
         {{{a_, b_}, {b_, c_}} :> {{a, c}},
          {MaxGeneration -> 3, MaxDestroyerEvents -> 1},
          {{1, 2}, {2, 3}, {3, 4}, {4, 5}},
          {{1, 3}, {3, 5}, {1, 5}}},
         {{{a_, b_}, {b_, c_}} :> {{a, c}},
          MaxGeneration -> 2,
          {{1, 2}, {2, 3}, {3, 4}, {4, 5}},
          {{1, 3}, {2, 4}, {1, 4}, {3, 5}, {2, 5}, {1, 4}, {2, 5}, {1, 5}}},
         {{{a_, b_}, {b_, c_}} :> {{a, c}},
          MaxGeneration -> 1,
          {{1, 2}, {2, 3}, {3, 4}, {4, 5}},
          {{1, 3}, {2, 4}, {3, 5}}},
         {{{_}} -> {}, {}, {{1}, {2}, {3}, {4}, {5}}, {}},
         {{{1}} -> {{2}}, MaxGeneration -> 1, {{1}, {1}, {1}}, {{2}, {2}, {2}}},
         {{{v[a1_], v[a2_]}, {v[a2_], v[a3_]}} :> {{v[a1], v[a3]}},
          MaxGeneration -> 1,
          {{v[1], v[2]}, {v[2], v[3]}},
          {{v[1], v[3]}}},
         (* Nested lists of vertices *)
         {ToPatternRules[{{2, 2, 1}, {2, 2, 2}} -> {{1, 1, 3}, {1, 1, 1}, {2, 1, 2}, {3, 3, 2}}],
          MaxGeneration -> 2,
          {Table[{0, 0, 0}, 3]},
          {}},
         {ToPatternRules[{{2, 2, 1}, {2, 2, 2}} -> {{1, 1, 3}, {1, 1, 1}, {2, 1, 2}, {3, 3, 2}}],
          MaxGeneration -> 1,
          {{{2}, {2}, 1}, {{2}, {2}, {2}}},
          {{1, 1, v2_ ? AtomQ}, {1, 1, 1}, {{2}, 1, {2}}, {v2_ ? AtomQ, v2_ ? AtomQ, {2}}}},
         {ToPatternRules[{{1, 1, 1}} -> {{1, 1, 1, 1}}],
          MaxGeneration -> 2,
          {Table[{0, 0, 0}, 3]},
          {ConstantArray[{0, 0, 0}, 4]}},
         (* Potential variable collision between different rule inputs and outputs *)
         {ToPatternRules[{{{1, 1}, {2, 3}} -> {{2, 1}, {2, 2}, {2, 3}, {4, 2}}, {{1, 2}, {1, 2}} -> {{3, 2}}}],
          MaxEvents -> 1,
          {{1, 0}, {6, 1}, {1, 0}, {1, 1}, {1, 0}, {7, 1}, {3, 0}, {3, 3}, {3, 1}, {8, 3}, {4, 0}, {4, 4}, {4, 0},
           {9, 4}, {2, 2}, {2, 2}, {2, 0}, {10, 2}, {2, 1}, {2, 2}, {2, 0}, {11, 2}, {5, 1}, {5, 5}, {5, 2}, {12, 5}},
          {{_Symbol, 0}}},
         {ToPatternRules[{{1, 2} -> {}, {1} -> {2}}], MaxEvents -> 1, {{1}}, {_ ? AtomQ}},
         {{0} :> {1, 2}, MaxEvents -> 2, {0}, {1, 2}},
         (* there is only one created expression because the empty set {} can only be matched once *)
         {{} :> {0}, MaxEvents -> 2, {}, {0}},
         {{x_, y_} /; OddQ[x + y] :> {x + y}, MaxDestroyerEvents -> 1, Range[10], {3, 7, 11, 15, 19}},
         {{x_, y_} /; Mod[x + y, 2] == 0 :> {x + y},
          MaxDestroyerEvents -> 1,
          Range[10],
          {4, 6, 12, 14, 14, 18, 28, 46}},
         {{x_, y_} /; x >= 8 :> {x - 8, y + 8},
          {MaxGeneration -> 20, MaxDestroyerEvents -> 1},
          Range[10],
          {__ ? (Not @* Negative)}},
         {{x___} /; Plus[x] == 5 && OrderedQ[{x}] :> {Length[{x}]}, MaxGeneration -> 2, {1, 2, 3, 5}, {1, 2, 3, 3}},
         {{x_, y_} /; x < y :> Module[{z = Hash[{x, y}]}, {z}],
          MaxDestroyerEvents -> 1,
          {1, 2, 3, 4},
          {Hash[{1, 2}], Hash[{3, 4}], Hash[Sort @ {Hash[{1, 2}], Hash[{3, 4}]}]}},
         {{x__, y__} /; OrderedQ[Catenate[{x, y}]] :> {Catenate[{x, y}]},
          MaxEventInputs -> 3,
          {{1}, {2}, {3}},
          {{1, 2}, {1, 3}, {2, 3}, {1, 2, 3}, {1, 2, 3}, {1, 2, 3}, {1, 2, 3}}},
         {{a__, b__} /; OrderedQ[{a, b}] :> {{a}, {b}},
          {MaxGeneration -> 1, MinEventInputs -> 3, MaxEventInputs -> 3},
          {1, 2, 3},
          {{1}, {2, 3}, {1, 2}, {3}}},
         {{Longest[a__], b__} /; OrderedQ[{a, b}] :> {{a}, {b}},
          {MaxGeneration -> 1, MinEventInputs -> 3, MaxEventInputs -> 3},
          {1, 2, 3},
          {{1, 2}, {3}, {1}, {2, 3}}},
         {{a_Integer, b_Integer} :> {a + b}, MaxGeneration -> 1, {1, 2, 3, "x"}, {3, 3, 4, 4, 5, 5}},
         {{PatternSequence[a_, b_], c_} :> {a + b + c}, MaxGeneration -> 1, {1, 2, 3}, ConstantArray[6, 6]},
         {{x_ | Repeated[x_, {2}]} :> {2 x}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 9]},
         {{Alternatives[]} :> {}, {}, Range[1000], {}}, (* empty Alternatives does not match to anything *)
         {{x_ ..} :> {x + 1}, MaxGeneration -> 1, {1, 1}, ConstantArray[2, 4]},
         {{Repeated[x_, 2]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 9]},
         {{Repeated[x_, {2, 3}]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 12]},
         {{Repeated[x_, {2}]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 6]},
         {{x_ ...} :> {x + 1}, MaxGeneration -> 1, {1}, {1, 2, 2, 2, 2}},
         {{RepeatedNull[x_, 2]} :> {x + 1}, MaxGeneration -> 1, {1, 1}, Join[{1}, ConstantArray[2, 9]]},
         {{RepeatedNull[x_, {2, 3}]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 12]},
         {{RepeatedNull[x_, {2}]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 6]},
         {{x : Except[1]} :> {x + 1}, MaxGeneration -> 1, Range[10], Range[3, 11]},
         {{x : Except[1, _Integer]} :> {x + 1}, MaxGeneration -> 1, {0, 1, "x"}, {1}},
         {{Longest[Repeated[x_, {2}]]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 6]},
         {{Shortest[Repeated[x_, {2}]]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 6]},
         {{OptionsPattern[]} :> {3}, MaxGeneration -> 1, {1, {"test" -> 2}}, {3, 3}},
         {{OptionsPattern[], OptionsPattern[]} :> {3}, MaxGeneration -> 1, {1, {"test" -> 2}}, {3, 3, 3}},
         {{PatternSequence[x_, y_]} :> {x + y}, MaxGeneration -> 1, {1, 2, 3}, {3, 3, 4, 4, 5, 5}},
         {{Verbatim[_], Verbatim[_]} :> {4}, MaxGeneration -> 1, {_, _, 2, 3}, {4, 4}},
         {{HoldPattern[_[x_ + x_]]} :> {0}, MaxGeneration -> 1, {Hold[2 + 2], Hold[2 + 3], Hold[x + x]}, {0, 0, 0, 0}},
         {{OrderlessPatternSequence[x_, y_]} :> {x + y},
          MaxGeneration -> 1,
          {1, 2, 3},
          Catenate[ConstantArray[#, 4] & /@ {3, 4, 5}]},
         {{KeyValuePattern[{}]} :> {3}, MaxGeneration -> 1, {1, {}, {"test" -> 2}}, {3, 3}},
         {{a_ /; OddQ[a], (b_ ? EvenQ)} :> {a + b}, MaxGeneration -> 1, {1, 2, 3, 4}, {3, 5, 5, 7}},
         {{a_ : 0} :> {a}, MaxGeneration -> 1, {1, 2, 3, 4}, {0, 1, 2, 3, 4, 0}},
         {{x_.} :> {x}, MaxGeneration -> 1, {1, 2}, {1, 2}},
         {{Longest[x_, 1]} :> {x + 1}, MaxGeneration -> 1, {1, 2}, {2, 3}},
         {{Shortest[x_, 1]} :> {x + 1}, MaxGeneration -> 1, {1, 2}, {2, 3}},
         (* A rule that can't match doesn't stop the others. *)
         {{HoldPattern[{Sequence[a_, b_]}] :> {0}, {x_} :> {x + 1}}, MaxGeneration -> 1, {1}, {2}},
         {HoldPattern @ {_[x_ + x_]} :> {0}, MaxGeneration -> 1, {Hold[2 + 2], Hold[2 + 3], Hold[x + x]}, {0, 0, 0, 0}},
         (* These numbers are the same according to SameQ, but the matcher tells them apart. *)
         {{{1., x_} :> {x}, {1. + $MachineEpsilon, x_} :> {{x}}}, MaxGeneration -> 1, {1., 1. + $MachineEpsilon, 5},
          {1. + $MachineEpsilon, {1.}, 5, {5}}},
         {{1., 1. + $MachineEpsilon} :> {0}, MaxGeneration -> 1, {1., 1. + $MachineEpsilon}, {0}},
         {{{___, x_, ___}, x_} :> {0}, MaxGeneration -> 1, {{1., 1. + $MachineEpsilon}, 1. + $MachineEpsilon}, {0}},
         {HoldPattern @ {_[2 + 2]} :> {0}, MaxGeneration -> 1, {Hold[2 + 2], Hold[4], f[4]}, {0}},
         {{x_} | HoldPattern[{x_, y_}] :> {x + y}, MaxGeneration -> 1, {1, 2, 3}, {1, 2, 3, 3, 3, 4, 4, 5, 5}},
         {{a_, b_} /; OddQ[a] && EvenQ[b] :> {a + b}, MaxGeneration -> 1, {1, 2, 3, 4}, {3, 5, 5, 7}},
         {x : {_, _} :> {Total[x]}, MaxGeneration -> 1, {1, 2, 3, 4}, {3, 3, 4, 4, 5, 5, 5, 5, 6, 6, 7, 7}},
         (* A left-hand side that is not written as a list, and is still matched to lists of tokens *)
         {x_List /; Total[x] == 5 :> {x}, {MaxGeneration -> 1, MaxEventInputs -> 2}, {1, 2, 3, 4, 5},
          {{5}, {1, 4}, {4, 1}, {2, 3}, {3, 2}}},
         {Except[{1, 2}, {a_, b_}] /; a < b :> {a + b}, MaxGeneration -> 1, {1, 2, 3, 4}, {4, 5, 5, 6, 7}},
         {Verbatim[{_, __}] :> {0}, MaxGeneration -> 1, {_, __, 1}, {0}},
         {{x_ | 1, f[x_]} :> {x}, MaxGeneration -> 1, {1, f[2]}, {2}},
         {{Repeated[___], 1} :> {0}, {MaxGeneration -> 1, MaxEventInputs -> 1}, {1, 2}, {0}},
         {{HoldComplete[Slot[1]]} :> {0}, MaxGeneration -> 1, {HoldComplete[Slot[1]], HoldComplete[1]}, {0}},
         {{f[x_, Slot[1]]} :> {x}, MaxGeneration -> 1, {f[3, Slot[1]], f[4, 5]}, {3}},
         {{f[HoldComplete_], g[HoldComplete_]} :> {0}, MaxGeneration -> 1, {f[Unique], g[Unique]}, {0}},
         {{1} :> {2}, MaxGeneration -> 1, {Key[1], 1}, {2}},
         {{a_, <|Except[a_] -> 1|>} :> {a}, MaxGeneration -> 1, {1, <|2 -> 1|>}, {1}},
         {{a_, b_} ? (Total[#] == 5 &) :> {a b}, MaxGeneration -> 1, {1, 2, 3, 4}, {4, 4, 6, 6}},
         {{x_?(Mod[#, 3] == 1 &)} :> {10 x}, MaxGeneration -> 1, Range[5], {10, 40}},
         {{x : Except[_?EvenQ]} :> {10 x}, MaxGeneration -> 1, Range[5], {10, 30, 50}},
         {{x : Except[_?(Function[n, n > 2])]} :> {10 x}, MaxGeneration -> 1, Range[5], {10, 20}}},

      VerificationTest[
        eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[{{1}} :> {}], MaxGeneration -> 1] @ {{1}}, 1],

      Function[literal,
          VerificationTest[
            eventCount @
              GenerateMultihistory[MultisetSubstitutionSystem[{Verbatim[literal], x_} :> {0}], MaxGeneration -> 1] @
                {literal, 1, 2},
            2]] /@
        {_?f, x_, x_ /; f[x]},

      (* The number of inputs is not limited, but outputs can't be used because of MaxGeneration. So, all matches have
         at most 6 inputs, even though there are more tokens. The second rule never matches. *)
      VerificationTest[
        eventCount @
          GenerateMultihistory[
              MultisetSubstitutionSystem[{{n__} :> {Total[{n}]}, {Alternatives[]} :> {}}], MaxGeneration -> 1] @
            Range[6],
        Sum[6! / (6 - inputCount)!, {inputCount, 6}]],

      (* The matcher treats different numbers in each of these pairs as the same. *)
      Function[values,
          VerificationTest[
            eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[{x_, x_} :> {0}], MaxGeneration -> 1] @ values,
            2]] /@ {
        Developer`ToPackedArray /@ {{1., 2.}, {1. + $MachineEpsilon, 2.}},
        f[NumericArray[#, "Real64"]] & /@ {{1., 2.}, {1. + $MachineEpsilon, 2.}},
        SparseArray /@ {{1., 0.}, {1. + $MachineEpsilon, 0.}}},

      (* There are many ways to split tokens between sequences. *)
      VerificationTest[
        eventCount @
          GenerateMultihistory[
              MultisetSubstitutionSystem[Catenate @ ConstantArray[{___Integer, ___String}, 20] :> {}],
              MinEventInputs -> 8] @
            Range[1/2, 15/2],
        0],

      (* There are too few tokens for elements after the first 20. *)
      VerificationTest[
        eventCount @
          GenerateMultihistory[
              MultisetSubstitutionSystem[
                Join[ConstantArray[_String, 20], Catenate @ ConstantArray[{___Integer, ___String}, 20]] :> {}],
              MaxGeneration -> 1] @
            Range[20],
        0],

      (* Packed and unpacked arrays are the same keys of an Association, but the matcher treats them differently. *)
      With[{
          packed = Developer`ToPackedArray[{1., 2.}],
          unpacked = Developer`FromPackedArray[Developer`ToPackedArray[{1., 2.}]],
          nearlyEqual = Developer`ToPackedArray[{1. + $MachineEpsilon, 2.}]},
        Function[{rules, init},
            VerificationTest[
              eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[rules], MaxGeneration -> 1] @ init,
              1]] @@@ {
          {{nearlyEqual} :> {0}, {packed, unpacked}},
          {{nearlyEqual} :> {0}, {unpacked, packed}},
          {{{packed} :> {0}, {unpacked} :> {0}}, {nearlyEqual}},
          {{{unpacked} :> {0}, {packed} :> {0}}, {nearlyEqual}}}
      ],

      VerificationTest[
        eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[{}]] @ {1, 2},
        0],

      (* Evolutions inside rules *)
      VerificationTest[
        allExpressions @ GenerateMultihistory[
            MultisetSubstitutionSystem[
              {n_} :> {eventCount @
                GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxGeneration -> 1] @ Range[n]}],
            MaxGeneration -> 1] @ {2, 3},
        {2, 3, 2, 6}],

      VerificationTest[
        TimeConstrained[GenerateSingleHistory[MultisetSubstitutionSystem[{x_} :> {x + 1}]] @ {1}, 0.1, "Aborted"],
        "Aborted"],

      VerificationTest[
        Catch[GenerateSingleHistory[MultisetSubstitutionSystem[{x_} :> Throw[x]]] @ {1}],
        1],

      (* Large evolutions *)
      VerificationTest[
        lastEventGeneration @
          GenerateMultihistory[MultisetSubstitutionSystem[{n_} :> {n + 1}], MaxGeneration -> 2000] @ {0},
        2000],

      VerificationTest[
        Last @ allExpressions @ GenerateSingleHistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}]] @ Range[1000],
        Total[Range[1000]]],

      (* Tests with side effects are only evaluated once for each candidate. *)
      Function[rule,
          VerificationTest[
            evaluationCount = 0;
            {allExpressions @ GenerateMultihistory[MultisetSubstitutionSystem[rule], MaxGeneration -> 1] @ {1, 2, 3},
             evaluationCount},
            {{1, 2, 3, 20}, 3}],
          HoldFirst] /@ Unevaluated @ {
        {n_?(++evaluationCount == 2 &)} :> {10 n},
        {n_ /; ++evaluationCount == 2} :> {10 n},
        {n_} /; ++evaluationCount == 2 :> {10 n}},

      (* Common functions can also evaluate parts of tokens. *)
      Function[{rule, token},
          VerificationTest[
            evaluationCount = 0;
            {eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[rule], MaxGeneration -> 1] @ {token},
             evaluationCount},
            {1, 1}]] @@@ {
        {{_?(#[] &)} :> {0}, ++evaluationCount == 1 &},
        {{f_ /; f[]} :> {0}, ++evaluationCount == 1 &},
        {{{list_, f_} /; VectorQ[list, f]} :> {0}, {{1}, ++evaluationCount == 1 &}},
        {{_?(First[#] == 1 &)} :> {0}, Hold[++evaluationCount]},
        {{Hold[n_] /; n == 1} :> {0}, Hold[++evaluationCount]},
        {{_?(Total[#] == 1 &)} :> {0}, <|1 :> ++evaluationCount|>},
        {{<|_?(First[#] == 1 &) -> 2|>} :> {0}, <|Hold[++evaluationCount] -> 2|>},
        {{HoldComplete_ /; ++evaluationCount == 1} :> {0}, 1}},

      (* ReplaceList evaluates conditions twice if there are default values. *)
      VerificationTest[
        evaluationCount = 0;
        {eventCount @
           GenerateMultihistory[
               MultisetSubstitutionSystem[{{f_ : (++evaluationCount <= 2 &)} /; f[]} :> {0}], MaxGeneration -> 1] @
             {{}},
         evaluationCount},
        {1, 2}],

      VerificationTest[
        evaluationCount = 0;
        {eventCount @
           GenerateMultihistory[
               MultisetSubstitutionSystem[{HoldPattern[<|1 -> ++evaluationCount|>]} :> {0}], MaxGeneration -> 1] @
             {1},
         evaluationCount},
        {0, 0}],

      (* Right-hand sides are only evaluated for matches that become events, and once for each of them. *)
      VerificationTest[
        evaluationCount = 0;
        {eventCount @
           GenerateSingleHistory[
               MultisetSubstitutionSystem[{a_, b_} /; a < b :> (evaluationCount++; {a, b + 1})], MaxEvents -> 10] @
             {1, 2, 3},
         evaluationCount},
        {10, 10}],

      VerificationTest[
        Block[{SetReplace`PackageScope`$libSetReplaceAvailable = False},
          Hold[Evaluate[GenerateMultihistory[MultisetSubstitutionSystem[{1} -> {2}], MaxEvents -> 1] @ {1}]]
        ],
        Hold[GenerateMultihistory[MultisetSubstitutionSystem[{1} -> {2}], MaxEvents -> 1] @ {1}],
        {GenerateMultihistory::noLibSetReplace}],

      Function[{rules, parameters, init, expectedMaxGeneration, expectedEventCount},
          VerificationTest[
            Through[{lastEventGeneration, eventCount} @
              GenerateMultihistory[MultisetSubstitutionSystem[rules], parameters] @ init],
            {expectedMaxGeneration, expectedEventCount}]] @@@
        {{{{a_, b_}} :> Module[{c}, {{a, c}, {c, b}}], MaxGeneration -> 7, {{1, 2}}, 7, 2^7 - 1},
         {{{_}} :> {}, {}, {{1}, {2}, {3}, {4}, {5}}, 1, 5},
         {{{x_}} :> {{x}}, MaxGeneration -> 0, {{1}, {2}, {3}, {4}, {5}}, 0, 0},
         {{{x_}} :> {{x}}, MaxGeneration -> 0.9, {{1}, {2}}, 0, 0},
         {{{{_}} :> {}, {{x_, _}} :> {{x}}}, MaxGeneration -> 2, {{1, 2}, {2}, {3}, {4}, {5}}, 2, 6}},

      (* Test invalid patterns *)
      testUnevaluated[
          eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[#], MaxGeneration -> 1] @ {{1}},
          {Pattern::patvar, GenerateMultihistory::ruleInstantiationMessage}] & /@
        {{{{Pattern[1, _], v2_}} :> {}, {{Pattern[2, _], v1_}} :> Module[{v2}, {v2}]},
         {{{Pattern[Pattern[a, _], _], v2_}} :> {}, {{Pattern[2, _], v1_}} :> Module[{v2}, {v2}]}},

      (* A rule with an invalid count matches nothing, and the other rules give the same events as without it.
         Negative counts used to give Indeterminate bounds, which dropped the events of the other rules. *)
      VerificationTest[
        eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[{#, {a_, b_} :> {a + b}}], MaxGeneration -> 1] @
          {1, 2},
        eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} :> {a + b}], MaxGeneration -> 1] @ {1, 2}
      ] & /@
        {{Repeated[__, -1], __} :> {}, {Repeated[__, {-1}], __} :> {}, {Repeated[__, 1.5], __} :> {}}
    }
  |>,
  "Multiset System Matching" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* This will not be necessary once we have properties. *)
      tokenEventData[multihistory_Multihistory] := Last @ SetReplaceTypeConvert[TokenEventSystem] @ multihistory;
      allExpressions[multihistory_Multihistory] := tokenEventData[multihistory]["Tokens"];
    ),
    "tests" -> {
      (* A rule is only tried on subsets within its own bounds, so a rule that never fires doesn't change the matches of
         another. The matcher matches {} to {Except[1] | PatternSequence[_, _]}, a weed, as each alternative takes one
         or two elements, so the empty subset would match if the second rule's bounds let it be tried. *)
      VerificationTest[
        allExpressions @ GenerateMultihistory[MultisetSubstitutionSystem[#], MaxEvents -> 1] @ {},
        {}
      ] & /@ {
        HoldPattern[{Except[1] | PatternSequence[_, _]} /; True] :> {99},
        {HoldPattern[{Except[1] | PatternSequence[_, _]} /; True] :> {99}, HoldPattern[{} /; False] :> {}}},

      Function[{rule, parameters, init, expectedCreatedExpressions},
        VerificationTest[allExpressions @ GenerateMultihistory[MultisetSubstitutionSystem[rule], parameters] @ init,
                         Join[init, expectedCreatedExpressions]]
      ] @@@ {
        (* multihistory branching *)
        {{{1} -> {2}, {1} -> {3}}, {}, {1}, {2, 3}},
        {{{1} -> {2}, {1} -> {3}}, MaxDestroyerEvents -> 1, {1}, {2}},
        (* no branchlike-expressions matching *)
        {{{1} -> {2}, {1} -> {3}, {2, 3} -> {4}}, {}, {1}, {2, 3}},
        (* no timelike-expressions matching *)
        {{{1} -> {2}, {2} -> {3}, {2, 3} -> {4}}, {}, {1}, {2, 3}},
        (* spacelike-expressions matching *)
        {{{1} -> {2, 3}, {2, 3} -> {4}}, {}, {1}, {2, 3, 4}},
        (* no instantiating the same match multiple times *)
        {{1} -> {2}, {}, {1}, {2}},
        (* no matching rules that don't match *)
        {{a_, a_} :> {0}, {}, {1, 2}, {}},
        (* no mixed spacelike/branchlike matching *)
        {{{{v, i}} -> {{v, 1}, {v, 2}},
          {{v, 1}} -> {{v, 1, 1}, {v, 1, 2}},
          {{v, 1, 1}, {v, 2}} -> {{v, f, 1}},
          {{v, 1, 2}, {v, 2}} -> {{v, f, 2}},
          {{v, f, 1}, {v, f, 2}} -> {{f}}},
         {},
         {{v, i}},
         {{v, 1}, {v, 2}, {v, 1, 1}, {v, 1, 2}, {v, f, 1}, {v, f, 2}}},
        (* single-history spacelike merging *)
        {{{{a_}, {a_, b_}} :> {{a, b}, {b}}, {{a_}, {a_}} :> {{a, a, a}}},
         MaxDestroyerEvents -> 1,
         {{a1}, {a1, a2}, {a2, a3}, {a3, m1}, {b1}, {b1, b2}, {b2, m1}, {m1, m2}},
         {{a1, a2}, {a2}, {a2, a3}, {a3}, {a3, m1}, {m1}, {b1, b2}, {b2}, {b2, m1}, {m1}, {m1, m2}, {m2}, {m1, m2},
          {m2}, {m2, m2, m2}}},
        (* multihistory spacelike merging *)
        {{{{a_}, {a_, b_}} :> {{b}}, {{a_}, {a_}} :> {{a, a, a}}},
         {},
         {{a1}, {a1, a2}, {a2, a3}, {a3, m1}, {b1}, {b1, b2}, {b2, m1}, {m1, m2}},
         {{a2}, {a3}, {m1}, {b2}, {m1}, {m2}, {m2}, {m1, m1, m1}, {m1, m1, m1}}},
        (* no single-history branchlike merging *)
        {{{{a_}, {a_, b_}} :> {{a, b}, {b}}, {{a_}, {a_}} :> {{a, a, a}}},
         MaxDestroyerEvents -> 1,
         {{o1}, {o1, a1}, {o1, b1}, {a1, a2}, {a2, a3}, {a3, m1}, {b1, b2}, {b2, m1}, {m1, m2}},
         {{o1, a1}, {a1}, {a1, a2}, {a2}, {a2, a3}, {a3}, {a3, m1}, {m1}, {m1, m2}, {m2}}},
        (* no multihistory branchlike merging *)
        {{{{a_}, {a_, b_}} :> {{b}}, {{a_}, {a_}} :> {{a, a, a}}},
         {},
         {{o1}, {o1, a1}, {o1, b1}, {a1, a2}, {a2, a3}, {a3, m1}, {b1, b2}, {b2, m1}, {m1, m2}},
         {{a1}, {b1}, {a2}, {a3}, {m1}, {b2}, {m1}, {m2}, {m2}}}},

      (* non-overlapping systems produce the same behavior *)
      VerificationTest[
        SameQ @@ (
          GenerateMultihistory[
            MultisetSubstitutionSystem[
              {{v1_, v2_}, {v2_, v3_, v4_}} :>
                Module[{v5 = Hash[{{v1, v2}, {v2, v3, v4}}]}, {{v2, v3}, {v3, v4, v5}, {v1, v2, v3, v4}}]],
            MaxEvents -> 30, MaxDestroyerEvents -> #] @ {{1, 2}, {2, 3, 4}} & /@ {1, Infinity})
      ]
    }
  |>,
  "Multiset System Ordering" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* These will not be necessary once we have properties. *)
      tokenEventData[multihistory_Multihistory] := Last @ SetReplaceTypeConvert[TokenEventSystem] @ multihistory;
      lastEventInputs[multihistory_Multihistory] := Last @ tokenEventData[multihistory]["EventInputs"];
      lastExpression[multihistory_Multihistory] := Last @ tokenEventData[multihistory]["Tokens"];
    ),
    "tests" -> {
      Function[{rule, init, lastEventInputsOutput},
        VerificationTest[lastEventInputs @ GenerateMultihistory[MultisetSubstitutionSystem[rule], MaxEvents -> 1][init],
                         lastEventInputsOutput]
      ] @@@ {
        {{{2, 3, 4} -> {X}, {3} -> {X}}, {1, 2, 3, 4, 5}, {3}},
        {{{b_, _}, {_, b_}} :> {}, {{1, 2}, {3, 4}, {4, 5}, {2, 3}, {a, b}, {b, c}, {5, 6}}, {4, 1}},
        {ToPatternRules[{{{1, 2}, {2, 3}} -> {{1, 3}, {2, 4}, {4, 3}}, {{1, 1}, {2, 1}} -> {{1, 1}}}],
         {{2, 2}, {1, 4}, {4, 2}, {1, 2}, {3, 5}, {5, 2}},
         {1, 3}}},

      Function[{rule, inits, lastExpressions},
        VerificationTest[
          lastExpression @* GenerateMultihistory[MultisetSubstitutionSystem[rule], MaxEvents -> 1] /@ inits,
          lastExpressions]
      ] @@@ {
        {{{{1, 2}, {2, 3}} -> {1}, {{4, 5}, {5, 6}} -> {2}},
         Permutations[{{1, 2}, {2, 3}, {4, 5}, {5, 6}}],
         Join[ConstantArray[1, 12], ConstantArray[2, 12]]},
        {{{1, 2, x_}, {1, 2, z_}} :> {{x, z}},
         Permutations[{{1, 2, x}, {1, 2, y}, {1, 2, z}}],
         {{x, y}, {x, z}, {y, x}, {y, z}, {z, x}, {z, y}}},
        {{{{1, 2, x_}, {1, 3, z_}} :> {{1, x, z}}, {{1, 2, x_}, {1, 2, z_}} :> {{2, x, z}}},
         Permutations[{{1, 2, x}, {1, 2, y}, {1, 3, z}}],
         {{2, x, y}, {1, x, z}, {2, y, x}, {1, y, z}, {1, x, z}, {1, y, z}}}}
    }
  |>,
  "Multiset System Selection and Stopping" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* These will not be necessary once we have properties. *)
      tokenEventData[multihistory_Multihistory] := Last @ SetReplaceTypeConvert[TokenEventSystem] @ multihistory;
      allExpressions[multihistory_Multihistory] := tokenEventData[multihistory]["Tokens"];
      eventCount[multihistory_Multihistory] := Length[tokenEventData[multihistory]["EventRuleIndices"]] - 1;
      maxEventGeneration[multihistory_Multihistory] := Max @ tokenEventData[multihistory]["EventGenerations"];
      terminationReason[multihistory_Multihistory] := tokenEventData[multihistory]["TerminationReason"];
      destroyerEventCounts[multihistory_Multihistory] := With[{data = tokenEventData[multihistory]},
        Lookup[Counts @ Catenate @ data["EventInputs"], Range @ Length @ data["Tokens"], 0]
      ];
    ),
    "tests" -> {
      Function[{
          rule, parameters, init, expectedMaxEventGeneration, expectedEventCount, expectedTerminationReason},
        VerificationTest[
          Through[{maxEventGeneration, eventCount, terminationReason} @
            GenerateMultihistory[MultisetSubstitutionSystem[rule], parameters] @ init],
          {expectedMaxEventGeneration, expectedEventCount, expectedTerminationReason}]
      ] @@@ {
        (* Complete is returned if MaxGeneration is reached because MaxGeneration is not a stopping condition *)
        {{_} :> {Unique[]}, MaxGeneration -> 2, {1}, 2, 2, "Complete"},
        {{_} :> {Unique[]}, MaxGeneration -> 0, {1}, 0, 0, "Complete"},
        {{_} :> {Unique[]}, {MaxGeneration -> 3, MaxEvents -> 2}, {1}, 2, 2, "MaxEvents"},
        {{_} :> {Unique[]}, MaxEvents -> 0, {1}, 0, 0, "MaxEvents"},
        (* MaxEvents larger than the largest machine integer can never be reached *)
        {{_} :> {Unique[]}, {MaxGeneration -> 2, MaxEvents -> 2^63}, {1}, 2, 2, "Complete"},
        {{_} :> {Unique[]}, {MaxGeneration -> 2, MaxEvents -> 1.*^30}, {1}, 2, 2, "Complete"},
        {ToPatternRules[{{0, 1}} -> {{0, 2}, {2, 1}}], MaxGeneration -> 3, {{0, 1}}, 3, 7, "Complete"},
        {ToPatternRules[{{0, 1}} -> {{0, 2}, {2, 1}}], MaxEvents -> 6, {{0, 1}}, 3, 6, "MaxEvents"},
        {ToPatternRules[{{0, 1}} -> {{0, 2}, {2, 1}}], {MaxGeneration -> 3, MaxEvents -> 6}, {{0, 1}},
         3, 6, "MaxEvents"},
        {ToPatternRules[{{0, 1}} -> {{0, 2}, {2, 1}}], {MaxGeneration -> 2, MaxEvents -> 6}, {{0, 1}},
         2, 3, "Complete"},
        {ToPatternRules[{{0, 1}, {1, 2}} -> {{0, 2}}], MaxDestroyerEvents -> 1, {{0, 1}, {1, 2}, {2, 3}, {3, 4}},
         2, 3, "Complete"},
        {ToPatternRules[{{0, 1}, {1, 2}} -> {{0, 2}}], MaxDestroyerEvents -> 2, {{0, 1}, {1, 2}, {2, 3}, {3, 4}},
         2, 6, "Complete"},
        {ToPatternRules[{{0, 1}, {1, 2}} -> {{0, 2}}], MaxDestroyerEvents -> 3, {{0, 1}, {1, 2}, {2, 3}, {3, 4}},
         3, 10, "Complete"},
        {ToPatternRules[{{0, 1}, {1, 2}} -> {{0, 2}}], {}, {{0, 1}, {1, 2}, {2, 3}, {3, 4}}, 3, 12, "Complete"},
        {ToPatternRules[{{0, 1}, {1, 2}} -> {{0, 2}}], MaxDestroyerEvents -> 0, {{0, 1}, {1, 2}, {2, 3}, {3, 4}},
         0, 0, "Complete"}},

      With[{init = {1, 2, 3, 4, 5, 2/3, 5/3, 7/3}},
        VerificationTest[
          allExpressions @ GenerateMultihistory[
            MultisetSubstitutionSystem[{n___} /; Plus[n] == 5 && OrderedQ[{n}] :> {{n}}],
            MinEventInputs -> #1, MaxEventInputs -> #2, MaxGeneration -> 1] @ init,
          Join[init, #3],
          SameTest -> MatchQ]
      ] & @@@
        {{1, 2, {{5}, {1, 4}, {2, 3}}}, {2, 3, {{1, 4}, {2, 3}, {1, 5/3, 7/3}, {2/3, 2, 7/3}}}, {2, 0, {}}},

      VerificationTest[
          destroyerEventCounts @ GenerateMultihistory[
            MultisetSubstitutionSystem[ToPatternRules[{{1, 2}, {2, 3}} -> {{2, 3}, {2, 4}, {3, 4}, {2, 1}}]],
            MaxDestroyerEvents -> #, MaxEvents -> 5] @ {{1, 1}, {1, 1}},
          #2,
          SameTest -> MatchQ] & @@@
       {{2, {2, 2, 2, 2, 1, 1, 0..}}, {3, {2, 2, 3, 1, 1, 1, 0..}}}
    }
  |>,
  "Multiset System Random Rules" -> <|
    "init" -> (
      (* The expected events come from trying ReplaceList on every sequence of tokens. So, unlike the implementation,
         they can't be wrong because we handle a pattern incorrectly to find out how many tokens it matches. *)

      (* All {rule, inputs, outputs, instantiation} in the event order of the system *)
      expectedMatches[rules_, tokens_, contents_, {minInputs_, maxInputs_}] := Catenate @ Catenate @ Table[
        MapIndexed[{rule, inputs, #1, First[#2]} &, ReplaceList[contents /@ inputs, rules[[rule]]]],
        {inputs, Catenate[Permutations /@ Subsets[tokens, {minInputs, maxInputs}]]},
        {rule, Length[rules]}];

      (* {rule, inputs, outputs} of all events. This will not be necessary once we have properties. *)
      events[multihistory_Multihistory] := With[{data = Last @ SetReplaceTypeConvert[TokenEventSystem] @ multihistory},
        MapThread[
          {#1, #2, data["Tokens"][[#3]]} &, Rest /@ Lookup[data, {"EventRuleIndices", "EventInputs", "EventOutputs"}]]
      ];

      expectedSingleHistory[rules_, init_, maxInputs_, maxEvents_] := Module[{
          contents = init, tokens = Range[Length[init]], events = {}, matches},
        Do[
          matches = expectedMatches[rules, tokens, contents[[#]] &, {1, maxInputs}];
          If[matches === {}, Break[]];
          With[{inputs = matches[[1, 2]], outputs = matches[[1, 3]]},
            AppendTo[events, matches[[1, ;; 3]]];
            tokens = Join[Complement[tokens, inputs], Length[contents] + Range[Length[outputs]]];
            contents = Join[contents, outputs]
          ];
        ,
          maxEvents
        ];
        events
      ];

      (* Events of a multihistory are the events of all its states. Each state comes from replacing the inputs of an
         event with its outputs in another one. Different states can have the same event, so events are named
         {rule, inputs, instantiation}, and tokens are named {creator event, index}. Tokens of the last generation can't
         be inputs, so they are not included in the states.
         Yields <|event -> output contents, ...|>. *)
      expectedEventsOfAllStates[rules_, init_, maxInputs_, maxGeneration_] := Module[{
          contents, generations, events = <||>, states, stateIndex = 1, state, event, outputs},
        states = {Table[{0, k}, {k, Length[init]}]};
        contents = AssociationThread[First[states] -> init];
        generations = AssociationThread[First[states] -> 0];
        While[stateIndex <= Length[states],
          If[Length[states] > $maxStates || Length[events] > $maxEvents, Return[Missing["TooManyEvents"], Module]];
          state = states[[stateIndex++]];
          Function[{rule, inputs, outputContents, instantiation},
            event = {rule, inputs, instantiation};
            outputs = Table[{event, k}, {k, Length[outputContents]}];
            events[event] = outputContents;
            AssociateTo[contents, Thread[outputs -> outputContents]];
            AssociateTo[generations, Thread[outputs -> 1 + Max[generations /@ inputs]]];
            states = DeleteDuplicates @ Append[
              states, Sort @ Join[Complement[state, inputs], Select[outputs, generations[#] < maxGeneration &]]];
          ] @@@ expectedMatches[rules, state, contents, {1, maxInputs}];
        ];
        events
      ];

      (* The next event is always the first one in the event order out of the ones with existing inputs. *)
      expectedMultihistory[rules_, init_, maxInputs_, maxGeneration_, maxDestroyerEvents_] := Module[{
          outputs = expectedEventsOfAllStates[rules, init, maxInputs, maxGeneration], tokenIndices,
          destroyerCounts = <||>, events = {}, possibleEvents, event, inputs},
        If[MissingQ[outputs], Return[outputs, Module]];
        tokenIndices = Association @ Table[{0, k} -> k, {k, Length[init]}];
        While[True,
          possibleEvents = Select[
            Keys[outputs],
            AllTrue[
              #[[2]], KeyExistsQ[tokenIndices, #] && Lookup[destroyerCounts, Key[#], 0] < maxDestroyerEvents &] &];
          If[possibleEvents === {}, Return[events, Module]];
          event = First @ SortBy[
            possibleEvents,
            With[{indices = tokenIndices /@ #[[2]]}, {Length[indices], Sort[indices], indices, #[[1]], #[[3]]}] &];
          inputs = event[[2]];
          AppendTo[events, {event[[1]], tokenIndices /@ inputs, outputs[event]}];
          Scan[(destroyerCounts[#] = Lookup[destroyerCounts, Key[#], 0] + 1) &, inputs];
          Do[tokenIndices[{event, k}] = Length[tokenIndices] + 1, {k, Length[outputs[event]]}];
          KeyDropFrom[outputs, {event}];
        ]
      ];

      (* Before a system completes, it tries all sequences of all tokens it has created, which is slow if there are
         many. So, we skip such systems. *)
      $maxEvents = 20;
      $maxStates = 100;

      (* In the parts of random rules, x and y are random names of single elements, s and t are random names of
         sequences, and n is a random integer. *)
      randomPart[parts_] := RandomChoice[parts] /. {
        x -> RandomChoice[{a, b, c}], y -> RandomChoice[{a, b, c}], s -> RandomChoice[{d, e}],
        t -> RandomChoice[{d, e}], n -> RandomInteger[{1, 3}]};
      randomPattern[] := randomPart @ RandomChoice @ {
        {Hold[{x_, y_}], Hold[x_], Hold[f[x_]], Hold[n]},
        {Hold[_], Hold[x_Integer], Hold[{x_, n}], Hold[{x_, {y_, _}}], Hold[x_[y_]], Hold[f[x_, y_ : 2]], Hold[x_ : 1],
         Hold[x_ /; x =!= 2], Hold[x_ /; y =!= 2], Hold[_ ? (# =!= 1 &)], Hold[x_ | {x_, _}], Hold[x_ | {y_, _}],
         Hold[x_ | PatternSequence[y_, _]], Hold[s__], Hold[s___], Hold[s__Integer], Hold[s : _ ..], Hold[x_ ..],
         Hold[x_ ...], Hold[Repeated[_, {2}]], Hold[Repeated[_, {1, 2}]], Hold[RepeatedNull[x_, 2]], Hold[Longest[s__]],
         Hold[Shortest[s__]], Hold[{s___, t___}], Hold[PatternSequence[x_, y_]],
         Hold[OrderlessPatternSequence[x_, f[y_]]], Hold[Except[x_]], Hold[Except[n]], Hold[Except[x_, y_]],
         Hold[Except[n, y_]], Hold[Verbatim[x_]], Hold[HoldPattern[x_]], Hold[HoldPattern[s__]],
         Hold[s__ /; Length[{s}] < 3], Hold[s__ ? (# =!= 1 &)]}};
      toRule[Hold[patterns___], Hold[condition_], Hold[output_]] := RandomChoice[{4, 4, 1, 1, 1, 1, 1} -> {
        {patterns} :> output,
        {patterns} /; condition :> output,
        HoldPattern[{patterns}] /; condition :> output,
        ({patterns} | {_, 1}) :> output,
        whole : {patterns} :> output,
        {patterns} ? (FreeQ[#, 3] &) :> output,
        Except[{1}, {patterns}] :> output}];
      randomRules[] := Table[
        toRule[
          Join @@ Table[randomPattern[], RandomInteger[{1, 3}]],
          randomPart @ {
            Hold[x =!= y], Hold[OrderedQ[{x, y}]], Hold[OrderedQ[{s}]], Hold[FreeQ[{a, b, c}, n]]},
          randomPart @ {Hold[{}], Hold[{x}], Hold[{{x, y}}], Hold[{f[x], y}], Hold[{{s}, {t}}]}],
        RandomInteger[{1, 2}]];
      randomInit[minLength_, maxLength_] := ReleaseHold @ Table[
        randomPart @ {Hold[{n, 1}], Hold[{n, 2}], Hold[n], Hold[f[n]], Hold[{n, {1, n}}], Hold[f[1, n]], Hold[x_]},
        RandomInteger[{minLength, maxLength}]];
    ),
    "tests" -> {
      SeedRandom[727];

      (* An extra event is enough to find a weed, so MaxEvents keeps evolutions with weeds from running for too long. *)

      (* All matches in one state *)
      Table[
        With[{
            rules = randomRules[], init = randomInit[1, 3],
            minInputs = RandomChoice[{1, 1, 2}], maxInputs = RandomChoice[{2, 3}]},
          With[{
              expected = expectedMatches[
                rules, Range[Length[init]], init[[#]] &, {minInputs, maxInputs}][[All, ;; 3]]},
            If[Length[expected] > $maxEvents,
              Nothing
            ,
              VerificationTest[
                events @
                  GenerateMultihistory[
                    MultisetSubstitutionSystem[rules],
                    MaxGeneration -> 1, MinEventInputs -> minInputs, MaxEventInputs -> maxInputs,
                    MaxEvents -> $maxEvents + 1] @ init,
                expected]
            ]
          ]
        ],
        2000],

      Table[
        With[{rules = randomRules[], init = randomInit[2, 5]},
          VerificationTest[
            events @
              GenerateSingleHistory[
                MultisetSubstitutionSystem[rules], MinEventInputs -> 1, MaxEventInputs -> 3, MaxEvents -> 6] @ init,
            expectedSingleHistory[rules, init, 3, 6]]
        ],
        200],

      (* It takes 3 generations to match tokens that can't exist together because of earlier events than the ones that
         created them. *)
      Table[
        With[{
            rules = randomRules[], init = randomInit[2, 4], maxDestroyerEvents = RandomChoice[{Infinity, Infinity, 2}]},
          With[{expected = expectedMultihistory[rules, init, 3, 3, maxDestroyerEvents]},
            If[MissingQ[expected] || Length[expected] > $maxEvents,
              Nothing
            ,
              VerificationTest[
                events @
                  GenerateMultihistory[
                    MultisetSubstitutionSystem[rules],
                    MaxGeneration -> 3, MaxDestroyerEvents -> maxDestroyerEvents,
                    MinEventInputs -> 1, MaxEventInputs -> 3, MaxEvents -> $maxEvents + 1] @ init,
                expected]
            ]
          ]
        ],
        1000]
    }
  |>
|>
