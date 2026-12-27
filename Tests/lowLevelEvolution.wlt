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

      (** A system that is registered but not initialized (e.g., because the initialization failed) should give an error
          instead of crashing the kernel. **)
      VerificationTest[
        Module[{system, handle},
          handle = CreateManagedLibraryExpression["SetReplace", system];
          LibraryFunctionLoad[$SetReplaceLibraryPath, #1, #2, #3][
            ManagedLibraryExpressionID[handle, "SetReplace"], ##4]
        ],
        LibraryFunctionError["LIBRARY_FUNCTION_ERROR", 6]
      ] & @@@ {
        {"hypergraphSubstitutionSystemReplace",
          {Integer, {Integer, 1, "Constant"}, Real}, "Void", {1, -1, -1, -1, -1}, -1.},
        {"hypergraphSubstitutionSystemTokens", {Integer}, {Integer, 1}},
        {"hypergraphSubstitutionSystemEvents", {Integer}, {Integer, 1}},
        {"hypergraphSubstitutionSystemMaxCompleteGeneration", {Integer}, Integer},
        {"hypergraphSubstitutionSystemTerminationReason", {Integer}, Integer}
      },

      (** A failed initialization should make WolframModel return unevaluated with a message instead of using the
          uninitialized system. It is simulated because the only public input known to cause it is a weed (#710). **)
      (* Held inside Block because the unevaluated result would evolve if evaluated again after Block exits. *)
      VerificationTest[
        Block[{SetReplace`setSubstitutionSystem$cpp`PackagePrivate`cpp$setInitialize =
            (LibraryFunctionError["LIBRARY_FUNCTION_ERROR", 6] &)},
          Hold[Evaluate[WolframModel[{{1, 2}} -> {{1, 2}}, {{1, 2}}, 1]]]
        ],
        Hold[WolframModel[{{1, 2}} -> {{1, 2}}, {{1, 2}}, 1]],
        {WolframModel::lowLevelInitFailed}
      ],

      (** A real failure of the initialization should have the same effect, including one where LibraryLink rejects an
          argument, so that the call returns unevaluated instead of a LibraryFunctionError. **)
      (* The second-to-last argument is the deduplication code. WolframModel never passes one that isn't an integer. *)
      VerificationTest[
        With[{initialize = SetReplace`setSubstitutionSystem$cpp`PackagePrivate`cpp$setInitialize},
          Block[{SetReplace`setSubstitutionSystem$cpp`PackagePrivate`cpp$setInitialize =
              (initialize @@ ReplacePart[{##}, -2 -> "invalid"] &)},
            Hold[Evaluate[WolframModel[{{1, 2}} -> {{1, 2}}, {{1, 2}}, 1]]]
          ]
        ],
        Hold[WolframModel[{{1, 2}} -> {{1, 2}}, {{1, 2}}, 1]],
        {LibraryFunction::cfsa, WolframModel::lowLevelInitFailed}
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

      (* As "a", the new vertex would make the second rule fire. Initial vertices and literals are numbered together
         in sorted order, so "a" gets 2, the first number after the initial state. *)
      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {{{x_}} :> Module[{n}, {{n, n}}], {{"a", "a"}} :> {{"boom"}}}|>,
          {{1}},
          Infinity,
          "EventsCount",
          Method -> "LowLevel",
          "EventSelectionFunction" -> #],
        1
      ] & /@ {"GlobalSpacelike", None},

      (* Literals only in rule inputs. As "a", the new vertex would make the second rule fire. *)
      VerificationTest[
        WolframModel[
          <|"PatternRules" -> {{{x_}} :> Module[{n}, {{n, n}}], {{"a", "a"}} :> {}}|>,
          {{1}},
          Infinity,
          "EventsCount",
          Method -> "LowLevel"],
        1
      ]
    }
  |>
|>
