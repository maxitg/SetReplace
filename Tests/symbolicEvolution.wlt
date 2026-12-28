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

      (** Pattern names in heads **)
      VerificationTest[
        SetReplace[{3}, {{op_[a_, b_]} :> {a + b}, {x_Integer} :> {op[x, x]}}, Method -> "Symbolic"],
        {op[3, 3]}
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

      (** Invalid Pattern in a head **)
      testUnevaluated[
        SetReplace[{{1}}, {{Pattern[1, _][v2_]} :> {}, {{v1_}} :> {v1}}, Method -> "Symbolic"],
        {Pattern::patvar}
      ],

      (** Patterns in outputs are kept as written, even invalid ones, as in Replace **)
      VerificationTest[
        SetReplace[{2}, {u_} :> {Pattern[1, _][u], g[u, Pattern[1, _]]}, Method -> "Symbolic"],
        {Pattern[1, _][2], g[2, Pattern[1, _]]}
      ],

      (** A pattern named List renames List heads in outputs, but not the list of outputs **)
      VerificationTest[
        SetReplace[{f[1]}, {List_[_]} :> {2, {3}}, Method -> "Symbolic"],
        {2, f[3]}
      ],

      (** Defaults in OptionsPattern, heads that Blank requires and priorities of Longest are kept as written **)
      VerificationTest[
        SetReplace[{f[]}, {f[OptionsPattern[{transform -> (h_[_] :> 0)}]]} :> {h}, Method -> "Symbolic"],
        {h}
      ],

      VerificationTest[
        SetReplace[{f[]}, {f[BlankNullSequence[h_], Longest[___, n_]]} :> {h, n}, Method -> "Symbolic"],
        {h, n}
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

      (** Expressions that contain patterns **)

      VerificationTest[
        SetReplace[{a | b, c}, {x_, y_} :> {f[x, y]}, Method -> "Symbolic"],
        {f[a | b, c]}
      ],

      VerificationTest[
        SetReplace[{1, a | b, 2}, {x_Integer, y_Integer} :> {x + y}, Method -> "Symbolic"],
        {a | b, 3}
      ],

      (* The second rule fires first because its input a | b is the oldest expression. *)
      VerificationTest[
        SetReplace[{a | b, 1}, {{x_Integer} :> {x + 1}, {x_Alternatives} :> {g[x]}}, Method -> "Symbolic"],
        {1, g[a | b]}
      ],

      VerificationTest[
        SetReplace[{a | b, c | d, e | f}, {x_, y_} :> {g[x, y]}, 2, Method -> "Symbolic"],
        {g[e | f, g[a | b, c | d]]}
      ],

      VerificationTest[
        SetReplace[{x_, c}, {u_, v_} :> {f[u, v]}, Method -> "Symbolic"],
        {f[x_, c]}
      ],

      (* x_ comes before the last rule input, so it is part of the match, and it must not bind the input x. *)
      VerificationTest[
        SetReplace[{1, x_, x}, {u_Integer, v_Symbol} :> {f[u, v]}, Method -> "Symbolic"],
        {x_, f[1, x]}
      ],

      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {x_Integer, y_Integer} :> {x + y}|>,
          {1, a | b, 2},
          <|"MaxEvents" -> 5|>,
          {"EventsCount", "AllExpressions"},
          Method -> "Symbolic"],
        {1, {1, a | b, 2, 3}}
      ],

      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {{a_, b_}} :> {{b, a}}|>,
          {{0}, {1, HoldPattern[2]}},
          <|"MaxEvents" -> 3|>,
          {"EventsCount", "FinalState"},
          Method -> #] & /@ {"LowLevel", "Symbolic"},
        ConstantArray[{3, {{0}, {HoldPattern[2], 1}}}, 2]
      ],

      (* With a vertex limit, the Symbolic method indexes vertices, which here include patterns such as _. *)
      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {{a_, b_}} :> {{b, a}}|>,
          {{0}, {1, HoldPattern[2]}, {_, 3}},
          <|"MaxEvents" -> 3, "MaxVertexDegree" -> 2|>,
          {"EventsCount", "FinalState"},
          Method -> #] & /@ {"LowLevel", "Symbolic"},
        ConstantArray[{3, {{0}, {3, _}, {1, HoldPattern[2]}}}, 2]
      ],

      (* The final state {HoldPattern[1]} must not be read as a pattern when complete generations are counted. *)
      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {x_} :> {HoldPattern[x]}|>,
          {1},
          1,
          {"CompleteGenerationsCount", "FinalState"},
          "IncludePartialGenerations" -> False,
          Method -> "Symbolic"],
        {1, {HoldPattern[1]}}
      ],

      (* x_ is not an input of the only event, but it is one when complete generations are counted. *)
      VerificationTest[
        SetReplace[{1, x_}, {u_} :> {f[u]}, Method -> "Symbolic"],
        {x_, f[1]}
      ],

      (** Literal symbols with the same names as pattern variables **)

      VerificationTest[
        SetReplace[{1, a}, {a_, a} :> {f[a]}, Method -> "Symbolic"],
        {f[1]}
      ],

      VerificationTest[
        SetReplace[{1, a}, {a_Integer, Except[a]} :> {g[a]}, Method -> "Symbolic"],
        {1, a}
      ],

      VerificationTest[
        SetReplace[{1, f[x]}, {x_Integer, y_ ? (FreeQ[#, x] &)} :> {g[x, y]}, Method -> "Symbolic"],
        {1, f[x]}
      ],

      (* The patterns of a rule inside a PatternTest function belong to that rule. *)
      VerificationTest[
        SetReplace[{f[1]}, {u_ ? (Replace[#, {f[y_] :> y > 0, _ -> False}] &)} :> {g[u], y}, Method -> "Symbolic"],
        {g[f[1]], y}
      ],

      (* The test of a Condition sees only the pattern variables of its own pattern. *)
      VerificationTest[
        SetReplace[{1, f[x]}, {x_Integer, y_ /; FreeQ[y, x]} :> {g[x, y]}, Method -> "Symbolic"],
        {1, f[x]}
      ],

      (* A Condition can have several tests. *)
      VerificationTest[
        SetReplace[#, {Condition[x_, x > 0, x < 5]} :> {x + 10}, Method -> "Symbolic"] & /@ {{2}, {7}},
        {{12}, {7}}
      ],

      VerificationTest[
        SetReplace[{1, a_}, {a_Integer, Verbatim[a_]} :> {f[a]}, Method -> "Symbolic"],
        {f[1]}
      ],

      (* The default value of an optional pattern is kept as written. *)
      VerificationTest[
        SetReplace[{f[1]}, {f[a_, b_ : (a_ -> a)]} :> {g[a, b]}, Method -> "Symbolic"],
        {g[1, a_ -> a]}
      ],

      (* A pattern test inside a condition is part of the condition, so it sees the pattern variables. *)
      VerificationTest[
        SetReplace[{1, 2}, {x_, y_} /; MatchQ[y, _ ? (# > x &)] :> {f[x, y]}, Method -> "Symbolic"],
        {f[1, 2]}
      ],

      (* Replace matches inside the associations of a pattern: their keys can be patterns, and their tests see them. *)
      VerificationTest[
        SetReplace[#, {<|h_ -> 1|>, h_[_]} :> {h}, Method -> "Symbolic"] & /@ {{<|f -> 1|>, f[2]}, {<|f -> 1|>, g[2]}},
        {{f}, {<|f -> 1|>, g[2]}}
      ],

      VerificationTest[
        SetReplace[{<|1 -> 5|>}, {<|_Integer -> x_|>} :> {x}, Method -> "Symbolic"],
        {5}
      ],

      VerificationTest[
        SetReplace[#, {<|h_Symbol -> <|k_ -> 1|>|>, h_[_]} :> {h, k}, Method -> "Symbolic"] & /@
          {{<|f -> <|g -> 1|>|>, f[2]}, {<|f -> <|g -> 1|>|>, a[2]}},
        {{f, g}, {<|f -> <|g -> 1|>|>, a[2]}}
      ],

      VerificationTest[
        SetReplace[{<|"a" -> <|"b" -> 2|>|>}, {<|"a" -> <|"b" -> z_ /; z > 1|>|>} :> {z}, Method -> "Symbolic"],
        {2}
      ],

      (* As in Replace, an association keeps its keys, even if a symbol in a key got a value after it was made. *)
      VerificationTest[
        Block[{k, association},
          association = <|k -> 0, 1 -> 1, 2 -> x_|>;
          k = 1;
          SetReplace[{<|1 -> 1, 2 -> 5|>}, {association} :> {x}, Method -> "Symbolic"]
        ],
        {<|1 -> 1, 2 -> 5|>}
      ],

      (* As in Replace, matched values are not substituted into atoms, such as an association that Rule evaluated, but
         they are into an association that RuleDelayed holds unevaluated. *)
      VerificationTest[
        SetReplace[{f}, #, Method -> "Symbolic"] & /@
          {{x_} -> {<|"a" -> x|>}, {x_} :> {<|"a" -> x|>}, {Association_} -> {<|"a" -> 1|>}},
        {{<|"a" -> x|>}, {<|"a" -> f|>}, {<|"a" -> 1|>}}
      ],

      (** Patterns that the left-hand side does not bind **)

      VerificationTest[
        SetReplace[{g[1]}, {u_} :> {h, x, u /. h_[x_] :> x}, Method -> "Symbolic"],
        {h, x, 1}
      ],

      VerificationTest[
        SetReplace[{f[1]}, {u_ /; MatchQ[u, h_[y_]]} :> {h, y}, Method -> "Symbolic"],
        {h, y}
      ],

      (** A pattern name in a head and a literal symbol with the same name **)

      VerificationTest[
        SetReplace[{g[1], 5}, {{h_[u_], h} :> {h[u + 1]}, {5} :> {h}}, 2, Method -> "Symbolic"],
        {g[2]}
      ]
    }
  |>
|>
