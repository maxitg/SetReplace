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
      Global`multisetRuleInputCountRange = SetReplace`PackageScope`multisetRuleInputCountRange;

      (* These will not be necessary once we have properties. *)
      allExpressions[Multihistory[_, data_]] := Normal @ data["Expressions"];
      eventCount[Multihistory[_, data_]] := data["EventRuleIndices"]["Length"] - 1;
      lastEventGeneration[Multihistory[_, data_]] := data["EventGenerations"]["Part", -1];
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
         {{a_Integer, b_Integer} :> {a + b}, MaxGeneration -> 1, {1, 2, 3, "x"}, {3, 3, 4, 4, 5, 5}},
         {{PatternSequence[a_, b_], c_} :> {a + b + c}, MaxGeneration -> 1, {1, 2, 3}, ConstantArray[6, 6]},
         {{x_ | Repeated[x_, {2}]} :> {2 x}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 9]},
         {{Alternatives[]} :> {}, {}, Range[1000], {}}, (* empty Alternatives does not match to anything *)
         {{x_ ..} :> {x + 1}, MaxGeneration -> 1, {1, 1}, ConstantArray[2, 4]},
         {{Repeated[x_, 2]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 9]},
         {{Repeated[x_, {2, 3}]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 12]},
         {{Repeated[x_, {2}]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 6]},
         {{a_, Repeated[b_, {0, 1}]} :> {a}, MaxGeneration -> 1, {1}, {1}},
         {{Repeated[x_, {0}]} :> {0}, MaxGeneration -> 1, {1}, {0}},
         {{x_ ...} :> {x + 1}, MaxGeneration -> 1, {1}, {1, 2, 2, 2, 2}},
         {{RepeatedNull[x_, 2]} :> {x + 1}, MaxGeneration -> 1, {1, 1}, Join[{1}, ConstantArray[2, 9]]},
         {{RepeatedNull[x_, {2, 3}]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 12]},
         {{RepeatedNull[x_, {2}]} :> {x + 1}, MaxGeneration -> 1, {1, 1, 1}, ConstantArray[2, 6]},
         {{x : Except[1]} :> {x + 1}, MaxGeneration -> 1, Range[10], Range[3, 11]},
         {{x : Except[1, _Integer]} :> {x + 1}, MaxGeneration -> 1, {0, 1, "x"}, {1}},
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
         (* x_. takes one element, since List has no Default *)
         {{x_.} :> {x + 1}, MaxGeneration -> 1, {1}, {2}},
         {{a_, b_.} :> {a + b}, MaxGeneration -> 1, {1, 2}, {3, 3}},
         {{a_, x_ : Sequence[]} :> {a + x}, MaxGeneration -> 1, {1, 2}, {3, 3}},
         {{{a_, b_.} :> {a + b}, {x_} :> {-x}}, MaxGeneration -> 1, {1, 2}, {-1, -2, 3, 3}},
         {HoldPattern @ {_[x_ + x_]} :> {0}, MaxGeneration -> 1, {Hold[2 + 2], Hold[2 + 3], Hold[x + x]}, {0, 0, 0, 0}},
         (* a rule that matches nothing does not block the other rules *)
         {{HoldPattern[{Sequence[a_, b_]}] :> {0}, {x_} :> {x + 1}}, MaxGeneration -> 1, {1}, {2}},
         {{Literal[x__]} :> {Length[{x}]}, MaxGeneration -> 1, {1, 2}, {1, 1, 2, 2}},
         {{x_} | HoldPattern[{x_, y_}] :> {x + y}, MaxGeneration -> 1, {1, 2, 3}, {1, 2, 3, 3, 3, 4, 4, 5, 5}},
         {{a_, b_} /; OddQ[a] && EvenQ[b] :> {a + b}, MaxGeneration -> 1, {1, 2, 3, 4}, {3, 5, 5, 7}},
         {x : {_, _} :> {Total[x]}, MaxGeneration -> 1, {1, 2, 3, 4}, {3, 3, 4, 4, 5, 5, 5, 5, 6, 6, 7, 7}},
         {Except[{1, 2}, {a_, b_}] /; a < b :> {a + b}, MaxGeneration -> 1, {1, 2, 3, 4}, {4, 5, 5, 6, 7}},
         {Verbatim[{_, __}] :> {0}, MaxGeneration -> 1, {_, __, 1}, {0}},
         (* inside an ordinary expression, Longest only orders the matches of one token *)
         {{f[Longest[x__], y__]} :> {{x}}, MaxGeneration -> 1, {f[1, 2, 3]}, {{1, 2}, {1}}}},

      VerificationTest[
        eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[{{1}} :> {}], MaxGeneration -> 1] @ {{1}}, 1],

      (* Ranges checked directly, because wrong ones would only slow matching down, or produce messages when matched. *)
      VerificationTest[multisetRuleInputCountRange[#1], #2] & @@@ {
        {HoldPattern[{Sequence[a_, b_], c_}] :> {}, {Infinity, 1}},
        {Literal[{a_, b_}] :> {}, {2, 2}},
        {{Repeated[_, k]} :> {}, {0, Infinity}},
        {{Repeated[Repeated[_, -1], {0, 2}], a_, b_} :> {}, {2, Infinity}},
        {{f[Except[0]] | PatternSequence[0, 0]} :> {}, {1, 2}},
        {{a_, Repeated[b_, {0, 1}]} :> {}, {1, 2}},
        {{Repeated[x_, {2, 3}], RepeatedNull[y_, {2}]} :> {}, {4, 5}}},

      (* Inference does not evaluate held rule inputs. *)
      VerificationTest[
        Module[{calls = 0, canary},
          canary[] := calls++;
          multisetRuleInputCountRange[
            HoldPattern[{Evaluate[canary[]], Repeated[_, Evaluate[canary[]]], Evaluate[canary[]] | _}] :> {}];
          calls],
        0],

      (* An undetermined range is a weed in the inference, so it gives a message, but the events stay right. Nothing is
         known to cause it, so a temporary first definition gives a fresh head a non-numeric range. *)
      With[{lengthRange = Symbol["SetReplace`MultisetSubstitutionSystem`PackagePrivate`sequencePatternLengthRange"]},
        VerificationTest[
          Internal`InheritedBlock[{lengthRange},
            DownValues[lengthRange] =
              Prepend[DownValues[lengthRange], HoldPattern[lengthRange[unknownLength[_]]] :> {k, k}];
            allExpressions @ GenerateMultihistory[
                MultisetSubstitutionSystem[{unknownLength[a_], b_} :> {a + b}], MaxGeneration -> 1] @
              {unknownLength[1], 2, 3}],
          {unknownLength[1], 2, 3, 3, 4},
          {MultisetSubstitutionSystem::ruleInputCountUnknown}]],

      Function[{rules, parameters, init, expectedMaxGeneration, expectedEventCount},
          VerificationTest[
            Through[{lastEventGeneration, eventCount} @
              GenerateMultihistory[MultisetSubstitutionSystem[rules], parameters] @ init],
            {expectedMaxGeneration, expectedEventCount}]] @@@
        {{{{a_, b_}} :> Module[{c}, {{a, c}, {c, b}}], MaxGeneration -> 7, {{1, 2}}, 7, 2^7 - 1},
         {{{_}} :> {}, {}, {{1}, {2}, {3}, {4}, {5}}, 1, 5},
         {{{x_}} :> {{x}}, MaxGeneration -> 0, {{1}, {2}, {3}, {4}, {5}}, 0, 0},
         {{{{_}} :> {}, {{x_, _}} :> {{x}}}, MaxGeneration -> 2, {{1, 2}, {2}, {3}, {4}, {5}}, 2, 6},
         {{_Longest, Verbatim[Shortest[1]]} :> {}, MaxGeneration -> 1, {Longest[1], Shortest[1]}, 1, 1},
         (* matcher weed workarounds: these match differently in Alternatives or Repeated, or next to other elements *)
         {{Optional[___] | 0} :> {}, MaxGeneration -> 1, {1, 2}, 1, 5},
         {{Optional[x__] | y_} :> {}, MaxGeneration -> 1, {1, 2}, 1, 6},
         {{PatternSequence[_., _.] ..} :> {}, MaxGeneration -> 1, {1, 2}, 1, 3},
         {{IgnoringInactive[a_], IgnoringInactive[b__]} :> {}, MaxGeneration -> 1, {1, 2, 3}, 1, 12},
         {{Except[1] | PatternSequence[_, _]} :> {}, MaxGeneration -> 1, {1, 2}, 1, 4},
         {{Except[1] | Repeated[_, 1], _} :> {}, MaxGeneration -> 1, {1, 2}, 1, 4},
         {{Except[1] | Repeated[_, {1}]} :> {}, MaxGeneration -> 1, {1, 2}, 1, 5},
         {{RepeatedNull[f[__ : 1], 0], u_.} :> {}, MaxGeneration -> 1, {f[1], f[2]}, 1, 2},
         {{RepeatedNull[f[__], 0], u_.} :> {}, MaxGeneration -> 1, {f[1], f[2]}, 1, 2},
         {{Except[1, IgnoringInactive[___]] | Repeated[_, {1}]} :> {}, MaxGeneration -> 1, {1, 2}, 1, 5},
         {{Repeated[f[_ : 1], {2}] | PatternSequence[_, _]} :> {}, MaxGeneration -> 1, {f[1]}, 1, 1},
         {{RepeatedNull[f[_ : 1], {2}] | PatternSequence[_, _]} :> {}, MaxGeneration -> 1, {f[1]}, 1, 1}},

      (* Lists, literals and non-System` heads take one element each. Otherwise, the last search for matches would try
         every ordered subset of tokens and time out. *)
      Function[{rules, parameters, init, expectedEventCount},
          VerificationTest[
            eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[rules], parameters] @ init,
            expectedEventCount,
            TimeConstraint -> 10]] @@@
        {{ToPatternRules[{{1, 2}, {2, 3}} -> {{1, 3}}], MaxDestroyerEvents -> 1, Table[{i, i + 1}, {i, 16}], 15},
         {{1, 1} -> {2}, MaxGeneration -> 1, ConstantArray[1, 6], 30},
         {{v[a_], v[b_]} :> {v[a + b]}, MaxDestroyerEvents -> 1, v /@ Range[8], 7},
         {{f[1][a_], f[1][b_]} :> {f[1][a + b]}, MaxDestroyerEvents -> 1, f[1] /@ Range[8], 7}},

      (* Reminders for a new WL version: these fail there until the version gate at the end of
         sequencePatternLengthRange in Kernel/MultisetSubstitutionSystem.m is raised, as the comment there describes. *)
      VerificationTest[multisetRuleInputCountRange[#], {2, 2}] & /@ {
        {DirectedEdge[a_, b_], DirectedEdge[b_, c_]} :> {DirectedEdge[a, c]},
        {a_ -> b_, b_ -> c_} :> {a -> c}},

      Function[{rules, parameters, init, expectedEventCount},
          VerificationTest[
            eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[rules], parameters] @ init,
            expectedEventCount,
            TimeConstraint -> 10]] @@@
        {{{DirectedEdge[a_, b_], DirectedEdge[b_, c_]} :> {DirectedEdge[a, c]},
          MaxDestroyerEvents -> 1,
          Table[DirectedEdge[i, i + 1], {i, 10}],
          9},
         {{a_ -> b_, b_ -> c_} :> {a -> c}, MaxDestroyerEvents -> 1, Table[i -> i + 1, {i, 10}], 9}},

      (* Longest and Shortest give an error wherever they apply to tokens, because the system chooses its own event
         order. *)
      testUnevaluated[
          GenerateMultihistory[MultisetSubstitutionSystem[#], MaxGeneration -> 1] @ {1, 2, 3},
          {GenerateMultihistory::ruleInputLongestShortest}] & /@
        {{Longest[x__]} :> {},
         {Shortest[x__]} :> {},
         {Longest[a__], b__} /; OrderedQ[{a, b}] :> {{a}, {b}},
         {PatternSequence[Longest[_], _]} :> {},
         {Longest[__, 1]} :> {},
         {Longest[x_, 1]} :> {x + 1},
         {Shortest[x_, 1]} :> {x + 1},
         {Longest[Repeated[x_, {2}]]} :> {x + 1},
         {Shortest[Repeated[x_, {2}]]} :> {x + 1},
         {Longest[]} :> {},
         (* inside pattern constructs *)
         {x_ | Longest[x__]} :> {},
         {Shortest[_] ..} :> {},
         {OrderlessPatternSequence[Longest[_], _]} :> {},
         {x : Longest[__]} :> {},
         {Longest[x__] /; Length[{x}] > 1} :> {},
         {Longest[_] ? IntegerQ} :> {},
         {Optional[Longest[x_], 0]} :> {},
         {IgnoringInactive[Longest[__]]} :> {},
         {Literal[Longest[x__, 1]]} :> {Length[{x}]},
         HoldPattern[{Shortest[x__]}] :> {},
         (* inside constructs whose ranges do not depend on their contents *)
         {Except[1] | Longest[__]} :> {},
         {Repeated[Longest[f[_ : 1]], 2]} :> {},
         (* around the list of the rule input *)
         Longest[{a__, b__}] :> {{a}, {b}},
         {x_} | {Shortest[x__]} :> {},
         Except[{1}, {Longest[x__]}] :> {},
         (* in one of several rules *)
         {{x_} :> {x}, {Longest[x__]} :> {}}},

      (* Test invalid patterns *)
      testUnevaluated[
          eventCount @ GenerateMultihistory[MultisetSubstitutionSystem[#], MaxGeneration -> 1] @ {{1}},
          {Pattern::patvar, GenerateMultihistory::ruleInstantiationMessage}] & /@
        {{{{Pattern[1, _], v2_}} :> {}, {{Pattern[2, _], v1_}} :> Module[{v2}, {v2}]},
         {{{Pattern[Pattern[a, _], _], v2_}} :> {}, {{Pattern[2, _], v1_}} :> Module[{v2}, {v2}]}}
    }
  |>,
  "Multiset System Matching" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* This will not be necessary once we have properties. *)
      allExpressions[Multihistory[_, data_]] := Normal @ data["Expressions"];
    ),
    "tests" -> {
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
      (* "InstantiationCounts" stores the sequences of expressions that were tried but do not match.
         "MaxDestroyerEvents" prevents some of these sequences to be tried in the first place, thus changing
         "InstantiationCounts" *)
      VerificationTest[
        With[{
            serializeMultihistory = (Normal /@ # &) /@ Normal /@ KeyDrop[Last @ #, "InstantiationCounts"] &,
            multihistories = GenerateMultihistory[
              MultisetSubstitutionSystem[
                {{v1_, v2_}, {v2_, v3_, v4_}} :>
                    Module[{v5 = Hash[{{v1, v2}, {v2, v3, v4}}]}, {{v2, v3}, {v3, v4, v5}, {v1, v2, v3, v4}}]],
                MaxEvents -> 30, MaxDestroyerEvents -> #] @ {{1, 2}, {2, 3, 4}} & /@ {1, Infinity}},
          SameQ @@ serializeMultihistory /@ multihistories]
      ]
    }
  |>,
  "Multiset System Ordering" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];

      (* These will not be necessary once we have properties. *)
      lastEventInputs[Multihistory[_, data_]] := data["EventInputs"]["Part", -1];
      lastExpression[Multihistory[_, data_]] := data["Expressions"]["Part", -1];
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
      allExpressions[Multihistory[_, data_]] := Normal @ data["Expressions"];
      eventCount[Multihistory[_, data_]] := data["EventRuleIndices"]["Length"] - 1;
      maxEventGeneration[Multihistory[_, data_]] := Max @ Normal @ data["EventGenerations"];
      terminationReason[Multihistory[_, data_]] := data["TerminationReason"];
      destroyerEventCounts[Multihistory[_, data_]] := Normal @ data["ExpressionDestroyerEventCounts"];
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
  "Multiset System Invalid Patterns" -> <|
    "init" -> (
      (* Rule inputs with invalid syntax, at least one per construct. Longest and Shortest give an error in any form,
         which the "Multiset System Rules" group tests. *)
      $invalidPatterns = {
        HoldPattern[{Pattern[x]}], HoldPattern[{Pattern[x, _, _]}], HoldPattern[{Repeated[]}],
        HoldPattern[{Repeated[_, 2, 3]}], HoldPattern[{Repeated[_, -1]}], HoldPattern[{Repeated[_, 2.5]}],
        HoldPattern[{Repeated[_, k]}], HoldPattern[{Repeated[_, {2, 1}]}], HoldPattern[{RepeatedNull[]}],
        HoldPattern[{RepeatedNull[_, -1]}], HoldPattern[{RepeatedNull[_, {2, 1}]}], HoldPattern[{HoldPattern[_, _]}],
        HoldPattern[{Literal[_, _]}], HoldPattern[{IgnoringInactive[]}], HoldPattern[{IgnoringInactive[_, _]}],
        HoldPattern[{Condition[_]}], HoldPattern[{PatternTest[_]}], HoldPattern[{PatternTest[_, IntegerQ, 1]}],
        HoldPattern[{Optional[]}], HoldPattern[{Optional[_, 1, 2]}]};
    ),
    "tests" -> {
      (* The matcher matches nothing with these. If one starts matching, a WL version made its syntax valid: give it a
         range in sequencePatternLengthRange, and remove it here. *)
      VerificationTest[
          Quiet @ Select[{{}, {1}, {1, 2}, {1, 2, 3}, {f[1], f[2]}}, Function[tokens, MatchQ[tokens, #]]], {}] & /@
        $invalidPatterns,

      (* Invalid inputs get {0, Infinity}, so that the matcher sees them and the user gets its message. The kernel's
         message names differ by construct and could change between versions, so check the stable
         GenerateMultihistory::ruleInstantiationMessage that follows them. *)
      VerificationTest[
          Quiet @ Check[
            GenerateMultihistory[MultisetSubstitutionSystem[# :> {}], MaxGeneration -> 1] @ {1, 2}; False,
            True,
            {GenerateMultihistory::ruleInstantiationMessage}],
          True] & /@
        $invalidPatterns
    }
  |>,
  "Multiset System Pattern Constructs" -> <|
    "init" -> (
      Global`multisetRuleInputCountRange = SetReplace`PackageScope`multisetRuleInputCountRange;

      (* Compare the computed ranges with the pattern matcher for every System` symbol s, in {s[args]} and in contexts
         where some constructs match differently. A violation shows the pattern, the list lengths the matcher matched
         and the range computed for it. On WL versions newer than the version gate, unknown heads are not limited, so
         this only checks a version once the gate is raised. *)
      trueQ[___] := True;
      $patternArgumentForms = {
        Hold[], Hold[_], Hold[__], Hold[___], Hold[x__], Hold[x___], Hold[_.], Hold[x_.], Hold[_Integer],
        Hold[__Integer], Hold[1], Hold[2], Hold[0], Hold["s"], Hold[{}], Hold[{_}], Hold[{__}], Hold[x], Hold[_ -> _],
        Hold[trueQ], Hold[True], Hold[Infinity], Hold[PatternSequence[_, _]], Hold[_, 2], Hold[_, 0], Hold[_, Infinity],
        Hold[_, {0, 2}], Hold[_, {2}], Hold[_, {0}], Hold[_, {1, 3}], Hold[__, 2], Hold[__, {0, 2}], Hold[___, {2}],
        Hold[x__, 2], Hold[_, _], Hold[__, __], Hold[_, __], Hold[__, _], Hold[_, ___], Hold[___, _], Hold[x_, x_],
        Hold[_, 1], Hold[__, 1], Hold[1, _], Hold[1, __], Hold[__, "s"], Hold["s", __], Hold[x, __], Hold[__, x],
        Hold[__, trueQ], Hold[trueQ, __], Hold[_, trueQ], Hold[x__, True], Hold[{_}, {__}], Hold[__, {}],
        Hold[_, _, _], Hold[__, __, __], Hold[_, __, 2], Hold[__, 2, 3], Hold[x, _, __], Hold[_, _, _, _]};
      $contextArgumentForms = {
        Hold[], Hold[_], Hold[__], Hold[___], Hold[x__], Hold[_.], Hold[1], Hold[{}], Hold[trueQ], Hold[True],
        Hold[PatternSequence[_, _]], Hold[_, 2], Hold[_, {0, 2}], Hold[__, 2], Hold[_, _], Hold[__, __], Hold[__, 1],
        Hold[1, __], Hold[__, trueQ], Hold[x__, True], Hold[_, _, _]};
      (* Contexts build held patterns from s and s[args]. HoldAllComplete keeps s[args] unevaluated, even for Evaluate
         and Sequence. *)
      $patternContexts = {
        {Function[{h, e}, HoldPattern[{e}], HoldAllComplete], $patternArgumentForms},
        {Function[{h, e}, HoldPattern[{h[_], e}], HoldAllComplete], $contextArgumentForms},
        {Function[{h, e}, HoldPattern[{e | PatternSequence[_, _]}], HoldAllComplete], $contextArgumentForms},
        {Function[{h, e}, HoldPattern[{e ..}], HoldAllComplete], $contextArgumentForms}};
      $patternTokenLists = {
        {1, 2, 3, 4}, {a, b, c, d}, {a, a, a, a}, {"a", "b", "c", "d"}, {{1}, {2}, {3}, {4}}, {{}, {}, {}, {}},
        {1 -> 2, 3 -> 4, 5 -> 6, 7 -> 8}, {1, a, "b", {2}}};
      matchedListLengths[pattern_] := Quiet @ TimeConstrained[
        MemoryConstrained[
          Union @ Flatten @ Table[
            If[TrueQ @ MatchQ[Take[tokens, n], pattern], n, Nothing], {tokens, $patternTokenLists}, {n, 0, 4}],
          10^8,
          $Aborted],
        5];
      patternRangeViolation[pattern_] := With[{
          lengths = matchedListLengths[pattern], range = multisetRuleInputCountRange[pattern :> {}]},
        If[lengths === $Aborted || lengths =!= {} && (Min[lengths] < First[range] || Max[lengths] > Last[range]),
          <|"Pattern" -> Extract[pattern, {1}, HoldForm], "MatchedLengths" -> lengths, "ComputedRange" -> range|>
        ,
          Nothing
        ]
      ];
      symbolPatterns[name_String] := With[{heldSymbol = ToExpression["System`" <> name, InputForm, Hold]},
        Flatten[
          Table[
            Replace[{heldSymbol, arguments}, {Hold[s_], Hold[args___]} :> context[[1]][s, s[args]]],
            {context, $patternContexts},
            {arguments, context[[2]]}],
          1]
      ];
      symbolPatternRangeViolations[name_String] := patternRangeViolation /@ symbolPatterns[name];
      (* The name of the failure the range computation throws, if any. *)
      ruleInputCountRangeFailure[pattern_] :=
        Catch[multisetRuleInputCountRange[pattern :> {}]; None, _Failure, First[#1] &];
    ),
    "tests" -> {
      (* One test per System` symbol, so that a failure names the construct. *)
      With[{name = #}, VerificationTest[symbolPatternRangeViolations[name], {}]] & /@
        DeleteCases[
          Select[Names["System`*"], MatchQ[ToExpression["System`" <> #, InputForm, Hold], Hold[_Symbol]] &],
          "Longest" | "Shortest"],

      (* Longest and Shortest give an error instead of a range, in every form here. The "Multiset System Rules" group
         tests more forms. *)
      With[{name = #},
          VerificationTest[
            Union[ruleInputCountRangeFailure /@ symbolPatterns[name]], {"ruleInputLongestShortest"}]] & /@
        {"Longest", "Shortest"}
    }
  |>
|>
