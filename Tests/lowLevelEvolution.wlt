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

      (** An initialization that really fails should make the evolution return $Failed with a message. These tests call
          the internal function because WolframModel rejects these arguments before the initialization. **)
      (* -1 is not an ordering function code, so the C++ code throws, and LibraryLink gives no message. *)
      VerificationTest[
        SetReplace`PackageScope`setSubstitutionSystem$cpp[
          WolframModel, {{1, 2}} -> {{1, 2}}, {{1, 2}}, <|SetReplace`PackageScope`$maxEvents -> 1|>, False, Infinity,
          {{-1, SetReplace`PackageScope`$forward}}, SetReplace`PackageScope`$globalSpacelike, None],
        $Failed,
        {WolframModel::lowLevelInitFailed}
      ],

      (* LibraryLink rejects the deduplication argument, which is not an integer, so the C++ code doesn't run. *)
      VerificationTest[
        SetReplace`PackageScope`setSubstitutionSystem$cpp[
          WolframModel, {{1, 2}} -> {{1, 2}}, {{1, 2}}, <|SetReplace`PackageScope`$maxEvents -> 1|>, False, Infinity,
          {{SetReplace`PackageScope`$ruleIndex, SetReplace`PackageScope`$forward}},
          SetReplace`PackageScope`$globalSpacelike, "invalid"],
        $Failed,
        {LibraryFunction::cfsa, WolframModel::lowLevelInitFailed}
      ]
    }
  |>
|>
