#!/usr/bin/env wolframscript

Check[
  Needs["GeneralUtilities`"];

  $setReplaceRoot = FileNameDrop[$InputFileName, -1];
  Get[FileNameJoin[{$setReplaceRoot, "DevUtils", "init.m"}]];
  Get[FileNameJoin[{$setReplaceRoot, "Kernel", "init.m"}]];
,
  Print["Could not get one of the dependencies. Exiting."];
  Exit[1];
];

Check[
  tests = Hold @ <|
    "Single-input rule" -> WolframModel[{{1, 2}} -> {{1, 3}, {1, 3}, {3, 2}}, Automatic, 10],
    "Medium rule" -> WolframModel[
      {{1, 2, 3}, {4, 3, 5}, {3, 6}} -> {{6, 7, 8}, {6, 9, 10}, {11, 8, 10}, {5, 2, 9}, {9, 9}, {1, 9}, {7, 5}, {8, 5}},
      Automatic, 13],
    "Sequential rule" -> WolframModel[{{1, 2, 2}, {3, 2, 4}} -> {{5, 4, 4}, {4, 3, 5}, {3, 5, 1}}, Automatic, 10000],
    "Large rule" -> WolframModel[
      {{1, 2}, {2, 1}, {1, 3}, {2, 3}, {3, 1}, {3, 2}} ->
        {{1, 2}, {2, 1}, {1, 3}, {2, 3}, {3, 1}, {3, 2}, {1, 4}, {2, 4}, {3, 4}, {4, 1}, {4, 2}, {4, 3}},
      Automatic, 4],
    "Exponential-match-count rule" -> WolframModel[{{1}, {1}, {1}} -> {{1}, {1}, {1}, {1}}, Automatic, 10],
    "CA emulator" -> WolframModel[
      {{{18, 18, 3}, {3, 19, 3}, {3, 3, 3, 3, 3}} ->
          {{1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10}, {1, 1, 5}, {5, 5, 5, 5, 5}, {5, 4, 5}, {1, 19, 1}, {1},
            {4, 12, 12}, {4}, {17, 14, 14}, {17}, {18, 18, 17}},
        {{18, 16, 18}, {16, 16, 20}, {16, 16}} ->
          {{1, 1, 14, 1}, {1, 1, 1, 12}, {1, 10, 10}, {1, 6, 1}, {6, 6}, {6, 6, 17}, {1, 1, 20}, {1}, {17, 14, 14},
            {17}, {4, 12, 12}, {4}, {18, 4, 18}},
        {{1, 1, 2}, {2, 11, 11}, {1, 15, 1}, {15, 13, 13}, {1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10},
            {1, 1, 1, 1, 1, 1}, {2, 2, 2, 2, 2, 2}, {15, 15, 15, 15, 15, 15}} ->
          {{10, 10, 11}, {10, 13, 10}, {10, 7, 7}, {10, 10, 10, 8}, {10, 10, 9, 10}, {10}, {12}, {14}, {12, 8, 8},
            {14, 9, 9}},
        {{1, 1, 2}, {2, 11, 11}, {1, 15, 1}, {15, 13, 13}, {1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10},
            {1, 1, 1, 1, 1, 1}, {2, 2, 2, 2, 2, 2}, {15}} ->
          {{10, 10, 11}, {10, 13, 10}, {10, 7, 7}, {10, 10, 10, 8}, {10, 10, 9, 10}, {10, 10, 10, 10, 10, 10},
            {12, 12, 12, 12, 12, 12}, {14, 14, 14, 14, 14, 14}, {12, 8, 8}, {14, 9, 9}},
        {{1, 1, 2}, {2, 11, 11}, {1, 15, 1}, {15, 13, 13}, {1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10}, {1},
            {2, 2, 2, 2, 2, 2}, {15, 15, 15, 15, 15, 15}} ->
          {{10, 10, 11}, {10, 13, 10}, {10, 7, 7}, {10, 10, 10, 8}, {10, 10, 9, 10}, {10, 10, 10, 10, 10, 10},
            {12, 12, 12, 12, 12, 12}, {14, 14, 14, 14, 14, 14}, {12, 8, 8}, {14, 9, 9}},
        {{1, 1, 2}, {2, 11, 11}, {1, 15, 1}, {15, 13, 13}, {1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10}, {1},
            {2, 2, 2, 2, 2, 2}, {15}} ->
          {{10, 10, 11}, {10, 13, 10}, {10, 7, 7}, {10, 10, 10, 8}, {10, 10, 9, 10}, {10}, {12}, {14}, {12, 8, 8},
            {14, 9, 9}},
        {{1, 1, 2}, {2, 11, 11}, {1, 15, 1}, {15, 13, 13}, {1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10},
            {1, 1, 1, 1, 1, 1}, {2}, {15, 15, 15, 15, 15, 15}} ->
          {{10, 10, 11}, {10, 13, 10}, {10, 7, 7}, {10, 10, 10, 8}, {10, 10, 9, 10}, {10, 10, 10, 10, 10, 10},
            {12, 12, 12, 12, 12, 12}, {14, 14, 14, 14, 14, 14}, {12, 8, 8}, {14, 9, 9}},
        {{1, 1, 2}, {2, 11, 11}, {1, 15, 1}, {15, 13, 13}, {1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10},
            {1, 1, 1, 1, 1, 1}, {2}, {15}} ->
          {{10, 10, 11}, {10, 13, 10}, {10, 7, 7}, {10, 10, 10, 8}, {10, 10, 9, 10}, {10, 10, 10, 10, 10, 10},
            {12, 12, 12, 12, 12, 12}, {14, 14, 14, 14, 14, 14}, {12, 8, 8}, {14, 9, 9}},
        {{1, 1, 2}, {2, 11, 11}, {1, 15, 1}, {15, 13, 13}, {1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10}, {1}, {2},
            {15, 15, 15, 15, 15, 15}} ->
          {{10, 10, 11}, {10, 13, 10}, {10, 7, 7}, {10, 10, 10, 8}, {10, 10, 9, 10}, {10, 10, 10, 10, 10, 10},
            {12, 12, 12, 12, 12, 12}, {14, 14, 14, 14, 14, 14}, {12, 8, 8}, {14, 9, 9}},
        {{1, 1, 2}, {2, 11, 11}, {1, 15, 1}, {15, 13, 13}, {1, 1, 1, 12}, {1, 1, 14, 1}, {1, 10, 10}, {1}, {2}, {15}} ->
          {{10, 10, 11}, {10, 13, 10}, {10, 7, 7}, {10, 10, 10, 8}, {10, 10, 9, 10}, {10}, {12}, {14}, {12, 8, 8},
            {14, 9, 9}}},
      {{3, 3, 3, 6}, {3, 3, 7, 3}, {3, 5, 5}, {3, 3, 1}, {3, 2, 3}, {3, 3, 3, 3, 3, 3}, {4, 6, 6}, {4, 4, 4, 4, 4, 4},
        {8, 7, 7}, {8, 8, 8, 8, 8, 8}, {1, 4, 1}, {1, 1, 1, 1, 1}, {2, 2, 8}, {2, 2}},
      64],
    "Growing mesh (few matches)" -> WolframModel[
      {{1, 2, 2}, {3, 1, 4}} -> {{2, 5, 2}, {2, 3, 5}, {4, 5, 5}}, Automatic, <|"MaxEvents" -> 10000|>],
    "Mesh with many matches" -> WolframModel[
      {{1, 2}, {2, 3}} -> {{2, 1}, {3, 2}}, List @@@ EdgeList[GridGraph[{50, 50}]], <|"MaxEvents" -> 5000|>],
    "Growing head (single match)" -> WolframModel[
      {{1}, {1, 2}} -> {{1, 3}, {3, 2}, {2}}, {{1}, {1, 1}}, <|"MaxEvents" -> 10000|>],
    "Head on a cycle (single match)" -> WolframModel[
      {{1}, {1, 2}} -> {{1, 2}, {2}},
      Append[List @@@ EdgeList[CycleGraph[1000, DirectedEdges -> True]], {1}],
      <|"MaxEvents" -> 10000|>],
    "Random walk (overlapping matches)" -> BlockRandom[
      WolframModel[
        {{1}, {1, 2}} -> {{1, 2}, {2}},
        Append[List @@@ EdgeList[DirectedGraph[GridGraph[{30, 30}]]], {1}],
        <|"MaxEvents" -> 10000|>,
        "EventOrderingFunction" -> "Random"],
      RandomSeeding -> 1],
    "Oldest edges first" -> WolframModel[
      {{1, 2}, {1, 3}} -> {{1, 3}, {1, 4}, {2, 4}, {3, 4}},
      {{1, 1}, {1, 1}},
      <|"MaxEvents" -> 3000|>,
      "EventOrderingFunction" -> {"OldestEdge", "RuleOrdering", "RuleIndex"}],
    "Newest edges first" -> WolframModel[
      {{1, 2}, {1, 3}} -> {{1, 3}, {1, 4}, {2, 4}, {3, 4}},
      {{1, 1}, {1, 1}},
      <|"MaxEvents" -> 5000|>,
      "EventOrderingFunction" -> {"NewestEdge", "RuleOrdering", "RuleIndex"}],
    "Multihistory up to a generation" -> WolframModel[
      {{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {2, 4}},
      {{1, 2}, {1, 3}},
      6,
      "EventSelectionFunction" -> "MultiwaySpacelike"],
    "Multihistory with an event limit" -> WolframModel[
      {{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {2, 4}},
      {{1, 1}, {1, 1}},
      <|"MaxEvents" -> 500|>,
      "EventSelectionFunction" -> "MultiwaySpacelike"],
    "Pattern rule with a condition" -> WolframModel[
      <|"PatternRules" -> {f[x_, y_], g[y_, z_]} /; x =!= z :> {f[x, z], g[z, y], f[y, x]}|>,
      Catenate @ Table[{f[i, i + 1], g[i + 1, i + 2]}, {i, 20}],
      <|"MaxEvents" -> 1000|>],
    "Multiset addition" -> GenerateMultihistory[
      MultisetSubstitutionSystem[{a_, b_} :> {a + b}],
      MaxGeneration -> 2, MinEventInputs -> 2, MaxEventInputs -> 2] @ {1, 2, 3, 4},
    "Multiset addition, single history" -> GenerateSingleHistory[
      MultisetSubstitutionSystem[{a_, b_} :> {a + b}]] @ Range[32]
  |>;

  $defaultMeasurementsCount = 5;

  $measurementsCount = If[Length @ $ScriptCommandLine >= 4,
    ToExpression[$ScriptCommandLine[[4]]]
  ,
    $defaultMeasurementsCount
  ];
  If[!IntegerQ[$measurementsCount] || $measurementsCount < 2,
    Print["The third argument should be an integer measurements count of at least 2."];
    Exit[1];
  ];

  Attributes[meanAroundTiming] = {HoldFirst};
  meanAroundTiming[expr_, resultsFunction_] :=
    MeanAround @ Table[First @ AbsoluteTiming[resultsFunction @ expr], $measurementsCount];

  (* run git by its absolute path, to work around the RunProcess weed described in GitExecutable *)
  $git = GitExecutable[];
  If[!StringQ[$git],
    Print["Could not find git on the PATH, which is ", Environment["PATH"], "."];
    Exit[1];
  ];

  (* git runs in the SetReplace repository, wherever the script is started from and whatever GIT_DIR is. *)
  git[args___String] :=
    RunProcess[{$git, "-C", ExpandFileName[$setReplaceRoot], args}, ProcessEnvironment -> GitProcessEnvironment[]];

  gitSucceededQ[result_] := AssociationQ[result] && result["ExitCode"] === 0;

  gitError[result_] := If[AssociationQ[result], StringTrim[result["StandardError"]], "git could not be run."];

  (* Returns the output of a git command, or prints its error and exits. *)
  gitOutput[args___String] := ModuleScope[
    result = git[args];
    If[!gitSucceededQ[result],
      Print["Could not run git ", StringRiffle[{args}], ": ", gitError[result]];
      Exit[1];
    ];
    StringTrim[result["StandardOutput"]]
  ];

  (* Plain rev-parse and checkout also accept file names and trees, so a reference has to name a commit. *)
  commitSHA[ref_String] := ModuleScope[
    result = git["rev-parse", "--verify", "--quiet", ref <> "^{commit}"];
    If[!gitSucceededQ[result],
      Print["Reference ", ref, " is not a commit."];
      Exit[1];
    ];
    StringTrim[result["StandardOutput"]]
  ];

  (* Checks out the starting branch, or the starting commit if HEAD was detached, and checks that this worked. *)
  restoreStart[] := ModuleScope[
    checkoutResult = If[$startBranch === None,
      git["checkout", "-q", "--detach", $startSHA]
    ,
      (* Checking out refs/heads/name would detach HEAD. Checking out name gives the branch, even if a tag has the same
         name. *)
      git["checkout", "-q", StringDelete[$startBranch, StartOfString ~~ "refs/heads/"], "--"]
    ];
    headResult = git["rev-parse", "--verify", "HEAD^{commit}"];
    branchResult = git["symbolic-ref", "--quiet", "HEAD"];
    If[!(gitSucceededQ[checkoutResult] &&
        gitSucceededQ[headResult] && StringTrim[headResult["StandardOutput"]] === $startSHA &&
        If[$startBranch === None,
          AssociationQ[branchResult] && branchResult["ExitCode"] === 1
        ,
          gitSucceededQ[branchResult] && StringTrim[branchResult["StandardOutput"]] === $startBranch
        ]),
      Print[
        "Could not return to ", Replace[$startBranch, None -> $startSHA], ". ",
        If[gitSucceededQ[checkoutResult],
          "git checkout succeeded, but HEAD is somewhere else."
        ,
          gitError[checkoutResult]
        ]];
      Exit[1];
    ];
  ];

  runTests[sha_, tests_, resultsFunction_] := ModuleScope[
    Print["Testing ", sha];
    checkoutResult = git["checkout", "-q", "--detach", sha];
    If[!gitSucceededQ[checkoutResult],
      Print["Could not check out ", sha, ": ", gitError[checkoutResult]];
      restoreStart[];
      Exit[1];
    ];
    CloseKernels[];
    {kernel} = LaunchKernels[1];
    result = ParallelEvaluate[
      Get[FileNameJoin[{$setReplaceRoot, "Kernel", "init.m"}]];
      Check[
        Function[{test}, meanAroundTiming[test, resultsFunction], HoldFirst] @@@
          KeyMap[ReleaseHold, ReleaseHold @ Map[Hold, tests, {3}]]
      ,
        $Failed
      ]
    ,
      kernel
    ];
    Print[""];
    result
  ];

  speedupDelta[0, new_] := Infinity;
  speedupDelta[old_, new_] := (old - new) / old;

  $startSHA = gitOutput["rev-parse", "--verify", "HEAD^{commit}"];

  If[gitOutput["status", "--porcelain", "--untracked-files=normal"] =!= "",
    Print["Current git tree must be clean."];
    Exit[1];
  ];

  (* The full name of the checked out branch, such as refs/heads/master, or None if HEAD is detached. *)
  $startBranch = With[{result = git["symbolic-ref", "--quiet", "HEAD"]},
    Which[
      gitSucceededQ[result], StringTrim[result["StandardOutput"]],
      AssociationQ[result] && result["ExitCode"] === 1, None,
      True, Print["Could not read HEAD: ", gitError[result]]; Exit[1]
    ]
  ];

  (* The branch, as a tag named master would take precedence over it *)
  $oldSHA = commitSHA[If[Length @ $ScriptCommandLine >= 2, $ScriptCommandLine[[2]], "refs/heads/master"]];
  $newSHA = If[Length @ $ScriptCommandLine >= 3, commitSHA @ $ScriptCommandLine[[3]], $startSHA];

  $oldResults = runTests[$oldSHA, tests, Quiet];
  $newResults = runTests[$newSHA, tests, Identity];
  restoreStart[];

  (* We need to return to the original branch before exiting. *)
  If[$oldResults === $Failed || $newResults === $Failed,
    Print["Messages occured while running the tests. Exiting."];
    Exit[1];
  ];

  $speedup = speedupDelta[$oldResults, $newResults];

  $redColor = "\033[0;31m";
  $greenColor = "\033[0;32m";
  $whiteColor = "\033[0;37m";
  $endColor = "\033[0m";

  differenceString[meanAround_] := With[{
      magnitude = QuantityMagnitude[meanAround, "Percent"]},
    (* Due to a weed in WL, MeanAround does not return Around if all values in the list are the same. *)
    magnitudeMean = If[Head[magnitude] === Around, magnitude["Value"], magnitude];
    magnitudeUncertainty = If[Head[magnitude] === Around, magnitude["Uncertainty"], 0];
    If[5 * magnitudeUncertainty < Abs[magnitudeMean], If[magnitudeMean > 0, $greenColor, $redColor], $whiteColor] <>
    FirstCase[MakeBoxes[magnitude, StandardForm],
              TemplateBox[{value_, error_}, "Around", ___] :> value <> " \[PlusMinus] " <> error <> " %",
              ToString[magnitudeMean] <> " \[PlusMinus] 0 %"] <>
    $endColor
  ];

  KeyValueMap[
    Print[
      #1,
      StringJoin[ConstantArray[" ", Max[40 - StringLength[#1], 1]]],
      differenceString[#2]] &,
    $speedup];
,
  Print["Message occurred while running the script. Exiting."];
  Exit[1];
]
