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
      {{1, 2}, {1, 3}} -> {{2, 4}, {3, 4}, {4, 1}, {1, 2}},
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

  $redColor = "\033[0;31m";
  $greenColor = "\033[0;32m";
  $cyanColor = "\033[0;36m";
  $endColor = "\033[0m";

  $defaultTarget = "10%";

  (* The probability that anything in the output is wrong, i.e., that any of the confidence intervals misses the actual
     change. *)
  $errorProbability = 0.05;

  (* With fewer rounds, confidence intervals are too wide to be useful. *)
  $minRounds = 4;

  (* Print uses a different channel, so its output can appear in a wrong order relative to WriteString. *)
  printLine[text___] := WriteString["stdout", text, "\n"];
  showStatus[status___] := WriteString["stdout", "\r\033[K", $cyanColor, status, $endColor];
  clearStatus[] := WriteString["stdout", "\r\033[K"];

  (* Stops the script, but lets it clean up first. *)
  fail[message__] := (
    clearStatus[];
    printLine[$redColor, message, $endColor];
    Throw[$Failed, fail]
  );

  (* run git by its absolute path, to work around the RunProcess weed described in GitExecutable *)
  $git = GitExecutable[];

  (* git runs in the SetReplace repository, wherever the script is started from and whatever GIT_DIR is. *)
  git[args___String] :=
    RunProcess[{$git, "-C", ExpandFileName[$setReplaceRoot], args}, ProcessEnvironment -> GitProcessEnvironment[]];

  (* Returns the output of a git command, or prints its error and stops. *)
  gitOutput[args___String] := ModuleScope[
    result = git[args];
    If[!AssociationQ[result] || result["ExitCode"] =!= 0,
      fail[
        "Could not run git ", StringRiffle[{args}], ": ",
        If[AssociationQ[result], StringTrim[result["StandardError"]], "git could not be run."]];
    ];
    StringTrim[result["StandardOutput"]]
  ];

  (* Plain rev-parse also accepts file names and trees, so a reference has to name a commit. *)
  commitSHA[ref_String] := Replace[git["rev-parse", "--verify", "--quiet", ref <> "^{commit}"], {
    KeyValuePattern[{"ExitCode" -> 0, "StandardOutput" -> sha_}] :> StringTrim[sha],
    _ :> fail["Reference ", ref, " is not a commit."]
  }];

  parseTarget[target_String] := ModuleScope[
    percentage = If[StringMatchQ[target, NumberString ~~ "%"], ToExpression[StringDrop[target, -1]], 0];
    If[percentage <= 0, fail["The third argument should be a percentage such as 10%, instead of ", target, "."]];
    percentage / 100
  ];

  (* Checks out a commit to a new directory, so that the current checkout can be used while the script is running. *)
  addWorktree[directory_, sha_] := (
    (* This checks out with reset, because checkout runs git hooks, which could still be running during the tests. *)
    gitOutput["worktree", "add", "--no-checkout", "--detach", directory, sha];
    gitOutput["-C", directory, "reset", "--hard"];
    (* Don't build the libraries that are already built. *)
    With[{libraryResources = FileNameJoin[{$setReplaceRoot, "LibraryResources"}]},
      If[DirectoryQ[libraryResources], CopyDirectory[libraryResources, FileNameJoin[{directory, "LibraryResources"}]]];
    ];
  );

  removeWorktrees[parentDirectory_, directories_] := (
    (* Windows does not delete libraries while they are loaded. *)
    CloseKernels[];
    git["worktree", "remove", "--force", #] & /@ directories;
    DeleteDirectory[parentDirectory, DeleteContents -> True];
  );

  (* Returns new kernels with the code from each of the directories. *)
  launchKernels[directories_] := ModuleScope[
    CloseKernels[];
    kernels = LaunchKernels[Length[directories]];
    loaded = With[{
        directoryByKernel = AssociationThread[ParallelEvaluate[$KernelID, kernels] -> directories]},
      ParallelEvaluate[
        Block[{Print}, Check[Get[FileNameJoin[{directoryByKernel[$KernelID], "Kernel", "init.m"}]]; True, False]],
        kernels]
    ];
    If[!AllTrue[loaded, TrueQ], fail["Messages occurred while loading SetReplace."]];
    kernels
  ];

  (* Returns $Failed if there are messages. *)
  timeTest[test_Hold, kernel_] := ParallelEvaluate[
    (* AbsoluteTiming can return zero. *)
    Quiet @ Check[Max[First @ AbsoluteTiming @ ReleaseHold @ test, 1.*^-6], $Failed],
    kernel];

  (* Student's t confidence interval for the mean of differences. Tests stop when their interval is conclusive, and if
     every check used the entire error probability, one of them would eventually be wrong by chance. So, the k-th check
     only uses 1 / (k (k + 1)) of it, which adds up to 1 for any number of checks. *)
  confidenceInterval[differences_, errorProbability_] := ModuleScope[
    count = Length[differences];
    check = count - $minRounds + 1;
    If[check < 1, Return[{-Infinity, Infinity}]];
    quantile = Quantile[StudentTDistribution[count - 1], 1 - errorProbability / (check * (check + 1)) / 2];
    Mean[differences] + {-1, 1} * quantile * StandardDeviation[differences] / Sqrt[count]
  ];

  (* margin is the largest Log[newTime / oldTime] to ignore, even if it is statistically significant. An interval
     narrower than the margin is always conclusive, so every test stops eventually. *)
  intervalConclusion[{low_, high_}, margin_] := Which[
    -margin < low && high < margin, "Same",
    high < 0, "Faster",
    low > 0, "Slower",
    True, "Unknown"
  ];

  (* Returns {Log[oldTime], Log[newTime]} for each of the tests, or $Failed if there are messages with the old code. The
     old and the new code run one right after the other, so that changes in the system load affect both. *)
  timePairs[tests_, kernels_, status_] := ModuleScope[
    Association @ KeyValueMap[Function[{name, test},
      showStatus[status, name];
      (* Random order, here and in compare, prevents systematic differences between the first and the second. *)
      times = AssociationMap[timeTest[test, kernels[#]] &, RandomSample[{"Old", "New"}]];
      If[times["New"] === $Failed,
        clearStatus[];
        ParallelEvaluate[ReleaseHold[test];, kernels["New"]]; (* This shows the messages, as timeTest hides them. *)
        fail["Messages occurred while running \"", name, "\" with the new code."];
      ];
      name -> If[times["Old"] === $Failed, $Failed, Log[Lookup[times, {"Old", "New"}]]]
    ], tests]
  ];

  (* Runs rounds of tests until there is a conclusion for each of them. Each round uses new kernels, because some tests
     are consistently a few percent slower in some kernels than in others with the same code, so repeating them in the
     same kernels would not average that out. *)
  compare[tests_, directories_, margin_] := ModuleScope[
    (* Building the library now keeps it out of launchTime. *)
    showStatus["Building libSetReplace"];
    launchKernels[Values[directories]];

    (* These have a pair of times from timePairs for each round. *)
    logTimes = AssociationMap[{} &, Keys[tests]];
    results = <||>;
    round = 0;
    While[Length[results] < Length[tests],
      round++;
      status = StringTemplate["[`1`/`2`] Round `3`: "][Length[results], Length[tests], round];
      showStatus[status, "loading SetReplace"];
      {launchTime, kernels} = AbsoluteTiming @ With[{order = RandomSample[{"Old", "New"}]},
        AssociationThread[order -> launchKernels[Lookup[directories, order]]]
      ];

      (* If only a few tests are left, repeat them, so that most of the time is not spent launching kernels. *)
      undecided = KeyDrop[tests, Keys[results]];
      repetitions = {};
      measuringStart = AbsoluteTime[];
      While[repetitions === {} || AbsoluteTime[] - measuringStart < launchTime,
        AppendTo[repetitions, timePairs[undecided, kernels, status]];
      ];

      KeyValueMap[Function[{name, pairs},
        If[MemberQ[pairs, $Failed],
          results[name] = <|"Conclusion" -> "Failed"|>;
        ,
          AppendTo[logTimes[name], Median[pairs]];
          interval = confidenceInterval[#2 - #1 & @@@ logTimes[name], $errorProbability / Length[tests]];
          conclusion = intervalConclusion[interval, margin];
          If[conclusion =!= "Unknown",
            results[name] = <|
              "Conclusion" -> conclusion, "Times" -> Exp[Mean[logTimes[name]]], "Ratios" -> Exp[interval]|>;
          ];
        ];
      ], Merge[repetitions, Identity]];
    ];
    clearStatus[];
    results
  ];

  formatTime[time_] := If[time < 1, formatNumber[1000 * time] <> " ms", formatNumber[time] <> " s"];
  formatNumber[number_] := StringDelete[ToString[NumberForm[number, 3]], "." ~~ EndOfString];

  formatChange[ratio_] := ToString[DecimalForm[100. * (ratio - 1), {Infinity, 1}, NumberSigns -> {"-", "+"}]] <> "%";

  printChanges[results_, conclusion_, color_] := With[{selected = Select[results, #["Conclusion"] === conclusion &]},
    If[Length[selected] > 0,
      printLine[color, conclusion, ":", $endColor];
      KeyValueMap[
        printLine[
          "  ", StringPadRight[#1, 40], StringRiffle[StringPadLeft[formatTime[#], 7] & /@ #2["Times"], " -> "], "  ",
          color, StringPadLeft[formatChange[Divide @@ Reverse[#2["Times"]]], 7], $endColor,
          " (", StringRiffle[formatChange /@ #2["Ratios"], " to "], ")"] &,
        selected];
      printLine[""];
    ];
  ];

  main[] := ModuleScope[
    If[!StringQ[$git], fail["Could not find git on the PATH, which is ", Environment["PATH"], "."]];
    arguments = Rest[$ScriptCommandLine];
    (* The full name of the branch, as a tag named master would take precedence over it *)
    oldSHA = commitSHA[If[Length[arguments] >= 1, arguments[[1]], "refs/heads/master"]];
    newSHA = commitSHA[If[Length[arguments] >= 2, arguments[[2]], "HEAD"]];
    targetString = If[Length[arguments] >= 3, arguments[[3]], $defaultTarget];
    margin = Log[1. + parseTarget[targetString]];

    printLine["Old: ", oldSHA];
    printLine["New: ", newSHA];
    If[gitOutput["status", "--porcelain", "--untracked-files=normal"] =!= "",
      printLine["There are uncommitted changes, which are not tested."];
    ];
    printLine[""];

    heldTests = Association @ Cases[tests, HoldPattern[name_ -> test_] :> (name -> Hold[test]), {2}];
    parentDirectory = CreateDirectory[];
    (* These have the same length, because the length of a path can affect performance. *)
    directories = FileNameJoin[{parentDirectory, #}] & /@ <|"Old" -> "old", "New" -> "new"|>;
    results = Internal`WithLocalSettings[
      Null
    ,
      showStatus["Checking out the commits"];
      MapThread[addWorktree, {Values[directories], {oldSHA, newSHA}}];
      compare[heldTests, directories, margin]
    ,
      removeWorktrees[parentDirectory, Values[directories]]
    ];

    printChanges[results, "Faster", $greenColor];
    printChanges[results, "Slower", $redColor];
    counts = Counts[Lookup[Values[results], "Conclusion"]];
    printLine[Lookup[counts, "Same", 0], " of ", Length[results], " tests changed by less than ", targetString, "."];
    failed = Keys[Select[results, #["Conclusion"] === "Failed" &]];
    If[failed =!= {},
      printLine["Not compared, because of messages with the old code: ", StringRiffle[failed, ", "], "."];
    ];
  ];

  If[Catch[main[], fail] === $Failed, Exit[1]];
,
  Print["Message occurred while running the script. Exiting."];
  Exit[1];
]
