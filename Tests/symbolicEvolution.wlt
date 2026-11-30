<|
  (* These are tests specific to Method -> "Symbolic" option of WolframModel.
     Other test groups (like globalSpacelikeEvolution and matching) should be used to test it as well. *)
  "symbolicEvolution" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];

      (* Assign variables that ToPatternRules would use to confuse setSubstitutionSystem as much as possible. *)
      v1 = v2 = v3 = v4 = v5 = 1;
    ),
    "tests" -> {
      (** Potential variable collision between different rule inputs and outputs **)
      VerificationTest[
        WolframModel[
          {{{1, 1}, {2, 3}} -> {{2, 1}, {2, 2}, {2, 3}, {4, 2}}, {{1, 2}, {1, 2}} -> {{3, 2}}},
          {{1, 0}, {6, 1}, {1, 0}, {1, 1}, {1, 0}, {7, 1}, {3, 0}, {3, 3}, {3, 1}, {8, 3}, {4, 0}, {4, 4}, {4, 0},
            {9, 4}, {2, 2}, {2, 2}, {2, 0}, {10, 2}, {2, 1}, {2, 2}, {2, 0}, {11, 2}, {5, 1}, {5, 5}, {5, 2}, {12, 5}},
          <|"MaxEvents" -> 1|>,
          "FinalState",
          Method -> "Symbolic"],
        {{6, 1}, {1, 1}, {1, 0}, {7, 1}, {3, 0}, {3, 3}, {3, 1}, {8, 3}, {4, 0}, {4, 4}, {4, 0}, {9, 4}, {2, 2}, {2, 2},
          {2, 0}, {10, 2}, {2, 1}, {2, 2}, {2, 0}, {11, 2}, {5, 1}, {5, 5}, {5, 2}, {12, 5}, {13, 0}}
      ],

      VerificationTest[
        SetReplace[{1}, ToPatternRules[{{1, 2} -> {}, {1} -> {2}}], Method -> "Symbolic"],
        {_ ? AtomQ},
        SameTest -> MatchQ
      ],

      (** Check invalid patterns produce a single message. **)
      testUnevaluated[
        SetReplace[
          {{1}},
          {{{Pattern[1, _], v2_}} :> {}, {{Pattern[2, _], v1_}} :> Module[{v2}, {v2}]},
          Method -> "Symbolic"],
        {Pattern::patvar}
      ],

      (** Nested Pattern in the inputs **)
      testUnevaluated[
        SetReplace[
          {{1}},
          {{{Pattern[Pattern[a, _], _], v2_}} :> {}, {{Pattern[2, _], v1_}} :> Module[{v2}, {v2}]},
          Method -> "Symbolic"],
        {Pattern::patvar}
      ],

      (** Single expression on the left-hand side **)
      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {0} :> {1, 2}|>, {0}, <|"MaxEvents" -> 2|>, Method -> "Symbolic"]["AllExpressions"],
        {0, 1, 2}
      ],

      (** Empty left-hand side **)
      VerificationTest[
        WolframModel[<|"PatternRules" -> {} :> {0}|>, {}, <|"MaxEvents" -> 2|>, Method -> "Symbolic"]["AllExpressions"],
        {0, 0}
      ],

      (** Conditions **)

      VerificationTest[
        WolframModel[<|"PatternRules" -> {x_, y_} /; OddQ[x + y] :> {x + y}|>, Range[10], Infinity]["AllExpressions"],
        {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 3, 7, 11, 15, 19}
      ],

      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {x_, y_} /; Mod[x + y, 2] == 0 :> {x + y}|>, Range[10], Infinity]["AllExpressions"],
        {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 4, 6, 12, 14, 14, 18, 28, 46}
      ],

      VerificationTest[
        AllTrue[
          WolframModel[<|"PatternRules" -> {x_, y_} /; x >= 8 :> {x - 8, y + 8}|>, Range[10], 20]["AllExpressions"],
          Not @* Negative]
      ],

      (** Rule input elements that cannot match exactly one set element **)

      testUnevaluated[
        WolframModel[<|"PatternRules" -> #|>, {1, 2, 3}, 1],
        {WolframModel::symbSequenceInput}
      ] & /@ {
        {PatternSequence[a_, b_]} :> {a + b},
        {Repeated[a_, {2}]} :> {a},
        {OrderlessPatternSequence[a_, b_]} :> {a + b},
        {a_, PatternSequence[]} :> {a},
        {Repeated[a_, {2, 3}]} :> {a},
        {Repeated[a_, {2, Infinity}]} :> {a},
        {PatternSequence[a_, b_] ..} :> {a + b},
        {s : PatternSequence[_, _] /; True} :> {s}
      },

      testUnevaluated[
        SetReplace[{1, 2, 3}, {{a_, b_} :> {a + b}, {PatternSequence[a_, b_]} :> {a b}}, Method -> "Symbolic"],
        {SetReplace::symbSequenceInput}
      ],

      VerificationTest[
        SetReplace[{1, 2, 3}, #],
        {2, 3, -1}
      ] & /@ {
        {PatternSequence[a_]} :> {-a},
        {Repeated[a_, {1}]} :> {-a},
        {a__} :> {-a},
        {RepeatedNull[a_]} :> {-a},
        {a_ | PatternSequence[a_, _]} :> {-a}
      },

      (** Lists on the left-hand side wrapped in HoldPattern or nested Condition **)

      testUnevaluated[
        SetReplace[{1, 2}, #],
        {SetReplace::symbWrappedInput}
      ] & /@ {
        HoldPattern[{a_, b_}] :> {a + b},
        HoldPattern[{a_, b_} /; a < b] :> {a + b},
        HoldPattern[{a_, b_}] /; a < b :> {a + b},
        ({a_, b_} /; a < b) /; b > 1 :> {a + b}
      },

      VerificationTest[
        SetReplace[{{1, 2}, {3, 4}}, #],
        {{3, 4}, 3}
      ] & /@ {{HoldPattern[{a_, b_}]} :> {a + b}, e : {a_, b_} :> {a + b}},

      VerificationTest[
        SetReplace[{1, 2, 3}, #],
        {1, 3, -2}
      ] & /@ {(n_ /; n > 1) /; n < 3 :> -n, HoldPattern[n_ /; n == 2] :> -n}
    }
  |>
|>
