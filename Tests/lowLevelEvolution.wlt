<|
  (* These are tests specific to Method -> "LowLevel" option of WolframModel (libSetReplace).
     Other test groups (like globalSpacelikeEvolution and matching) should be used to test libSetReplace as well. *)
  "lowLevelEvolution" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
    ),
    "tests" -> {
      (** Relatively large prime number of rules to verify all rules are allocated to threads when matching. **)
      VerificationTest[
        WolframModel[
          Array[{Range[1, #1]} -> {} &, 59],
          Array[Range[1, #1] &, 59],
          "FinalState"],
        {},
        SameTest -> SameQ
      ],

      (** New vertices should not take the names of rule literals that are not in the initial state. **)
      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {{x_, y_, "blue"}} :> Module[{z}, {{x, z, "green"}, {z, y, "red"}}]|>,
          {{1, 2, "blue"}},
          1,
          "FinalState",
          Method -> "LowLevel"],
        {{1, z_Symbol, "green"}, {z_Symbol, 2, "red"}},
        SameTest -> MatchQ
      ],

      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {{{x_}} :> Module[{n}, {{n, n}}], {{"t", "t"}} :> {{"boom"}}}|>,
          {{1}},
          Infinity,
          "EventsCount",
          Method -> "LowLevel",
          "EventSelectionFunction" -> #],
        1
      ] & /@ {"GlobalSpacelike", None}
    }
  |>
|>
