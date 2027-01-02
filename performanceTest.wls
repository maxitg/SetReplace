#!/usr/bin/env wolframscript

$defaultTarget = "10%";
$defaultFalsePositiveRate = "0.3%";
$defaultFalseNegativeRate = "1%";

If[MemberQ[Rest[$ScriptCommandLine], "--help" | "-h"],
  Print[StringRiffle[{
    "Usage: ./performanceTest.wls [oldCommit [newCommit [target]]] [flags]",
    "",
    "Compares the performance of two commits, and lists the tests that became faster or slower.",
    "",
    "  oldCommit  master by default.",
    "  newCommit  HEAD by default.",
    "  target     The difference that is small enough to ignore, " <> $defaultTarget <> " by default.",
    "",
    "  --false-positive-rate RATE, -fpr RATE",
    "      The largest probability that any of the listed changes is not real, for all tests together,",
    "      " <> $defaultFalsePositiveRate <> " by default.",
    "  --false-negative-rate RATE, -fnr RATE",
    "      The largest probability that a change as large as the target is missed, i.e., reported as smaller,",
    "      for each test separately, " <> $defaultFalseNegativeRate <> " by default.",
    "      Only tests that changed can be missed. Smaller values take longer.",
    "  --help, -h",
    "      Show this message.",
    "",
    "The probabilities assume that the noise is close to normally distributed and independent between rounds."
  }, "\n"]];
  Exit[0];
];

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
      32],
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
  $yellowColor = "\033[1;33m";
  $cyanColor = "\033[0;36m";
  $endColor = "\033[0m";

  (* Times are for the fastest of this many runs. Other processes can only make tests slower, and the first run in a
     kernel can have one-time costs. *)
  $repetitions = 2;

  (* Progress is only shown on a terminal. CI might have one too, but it keeps every update in its log. *)
  $terminalQ = $OperatingSystem =!= "Windows" && Environment["CI"] =!= "true" && Run["test -t 1"] === 0;

  (* Otherwise, arrows are printed as \[UpArrow] if the locale is not UTF-8. *)
  $CharacterEncoding = "UTF-8";

  (* Print uses a different channel, so its output can appear in a wrong order relative to WriteString. *)
  printLine[text___] := WriteString["stdout", text, "\n"];

  (* Shows lines in place of the ones that it showed before. They should fit the terminal, because the cursor can't move
     back to the lines that were scrolled out of it. So, this drops the first lines and disables wrapping. *)
  $progressLineCount = 0;
  showProgress[lines_List] := If[$terminalQ,
    With[{visibleLines = Take[lines, -Min[Length[lines], $terminalHeight - 1]]},
      WriteString["stdout",
        "\r", If[$progressLineCount > 0, "\033[" <> ToString[$progressLineCount] <> "A", ""],
        "\033[?7l", StringJoin[# <> "\033[K\n" & /@ visibleLines], "\033[?7h\033[J"];
      $progressLineCount = Length[visibleLines];
    ];
  ];
  showStatus[status___] := showProgress[{StringJoin[$cyanColor, status, $endColor]}];
  clearProgress[] := showProgress[{}];

  updateTerminalSize[] := If[$terminalQ,
    {$terminalHeight, $terminalWidth} = Replace[
      Quiet[FromDigits /@ StringSplit[RunProcess[{"/bin/sh", "-c", "stty size < /dev/tty"}, "StandardOutput"]]],
      Except[{_ ? Positive, _ ? Positive}] -> {24, 80}];
  ];
  updateTerminalSize[];

  fitsTerminalQ[line_] :=
    StringLength[StringDelete[line, "\033[" ~~ (DigitCharacter | ";").. ~~ "m"]] <= $terminalWidth;

  (* Stops the script, but lets it clean up first. *)
  fail[message__] := (
    clearProgress[];
    printLine[$redColor, message, $endColor];
    Throw[$Failed, $$fail]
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

  parsePercentage[name_, string_String, max_] := ModuleScope[
    percentage = If[StringMatchQ[string, NumberString ~~ "%"], ToExpression[StringDrop[string, -1]], 0];
    If[!(10^-9 < percentage < max),
      fail["The ", name, " should be a positive percentage", If[max < Infinity, " below " <> ToString[max] <> "%", ""],
        ", such as 1%, instead of ", string, "."];
    ];
    percentage / 100.
  ];

  (* Ctrl-C makes kernels wait for an answer to a menu, which wolframscript does not show (a Wolfram weed). To work
     around that, this moves them, including the ones launched later, out of the process group that gets the signal. The
     shell stays there, and creates the file if it gets the signal. It exits when this kernel closes its input. *)
  detectInterrupts[file_] := If[$OperatingSystem =!= "Windows",
    $interruptFile = file;
    SetEnvironment["INTERRUPT_FILE" -> file];
    $interruptDetector = OpenWrite["!trap 'touch \"$INTERRUPT_FILE\"' INT HUP TERM; cat > /dev/null"];
    (* setpgid is from the C library. macOS does not have a file for it, but it can be found as a dependency. *)
    ForeignFunctionLoad[$SetReplaceLibraryPath, "setpgid", {"CInt", "CInt"} -> "CInt"][0, 0];
  ];

  stopIfInterrupted[] := If[StringQ[$interruptFile] && FileExistsQ[$interruptFile], Throw[Null, $$interrupt]];

  (* The name is followed by the process ID, so that the next runs can tell if the directory is still used. *)
  $directoryName = "SetReplacePerformanceTest-";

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

  (* Only deletes what the script has created. If git can't remove a worktree, the directory is not empty and stays. *)
  removeWorktrees[parentDirectory_] := (
    git["worktree", "remove", "--force", FileNameJoin[{parentDirectory, #}]] & /@ {"old", "new"};
    Quiet[DeleteFile[FileNameJoin[{parentDirectory, "interrupted"}]]];
    Quiet[DeleteDirectory[parentDirectory]];
  );

  (* Removes the worktrees of the runs that did not do it themselves, e.g., because they were killed. *)
  removeStaleWorktrees[] := ModuleScope[
    parentDirectories = FileNames[$directoryName ~~ DigitCharacter.., $TemporaryDirectory];
    processes = If[parentDirectories === {}, {}, Quiet[SystemProcesses[]]];
    If[ListQ[processes],
      usedIDs = ToString /@ DeleteCases[#["PID"] & /@ processes, $ProcessID];
      removeWorktrees /@
        Select[parentDirectories, !MemberQ[usedIDs, StringDelete[FileNameTake[#], $directoryName]] &];
    ];
  ];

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

  (* Returns $Failed if the test fails, has messages, or is not evaluated, e.g., because the old code does not have a
     function that it uses. In that case, the result starts with this function. *)
  timeTest[test_Hold, kernel_] := ParallelEvaluate[
    Quiet @ Check[
      Replace[
        AbsoluteTiming[ReleaseHold[test]],
        {time_, result_} :> With[{symbol = NestWhile[Head, Head[result], !AtomQ[#] &]},
          If[FailureQ[result] || Context[symbol] === "SetReplace`" && !FreeQ[test, symbol],
            $Failed
          ,
            Max[time, 1.*^-6] (* AbsoluteTiming can return zero. *)
          ]
        ]
      ]
    ,
      $Failed
    ],
    kernel];

  (* With fewer rounds, confidence intervals are usually too wide to be useful. Smaller error probabilities also need
     more rounds, as otherwise they are exceeded if the noise is not exactly normally distributed. *)
  firstCheckedRound[errorProbability_] := If[errorProbability < 0.002, 6, 4];
  minRounds[errorProbabilities_] := Min[firstCheckedRound /@ Values[errorProbabilities]];

  (* Student's t confidence interval for a mean of count values. Tests stop when their interval is conclusive, and if
     every check used the entire error probability, one of them would eventually be wrong by chance. So, the k-th check
     only uses 1 / (k (k + 1)) of it, which adds up to at most 1 for any number of checks. *)
  confidenceInterval[count_, mean_, standardDeviation_, errorProbability_] :=
    If[count < firstCheckedRound[errorProbability],
      {-Infinity, Infinity}
    ,
      mean + {-1, 1} * studentTQuantile[count, errorProbability] * standardDeviation / Sqrt[count]
    ];

  studentTQuantile[count_, errorProbability_] := studentTQuantile[count, errorProbability] =
    With[{check = count - firstCheckedRound[errorProbability] + 1},
      -Quantile[StudentTDistribution[count - 1], errorProbability / (check * (check + 1)) / 2]
    ];

  (* A difference is ignored if the entire interval for the "Same" is within the margin, even if it is statistically
     significant. The output shows the interval for "Changed". If both are narrower than the margin, one of them is
     always conclusive, so every test stops eventually. *)
  intervalConclusion[intervals_, margin_] := Which[
    -margin < First[intervals["Same"]] && Last[intervals["Same"]] < margin, "Same",
    Last[intervals["Changed"]] < 0, "Faster",
    First[intervals["Changed"]] > 0, "Slower",
    True, "Undecided"
  ];

  (* logTimes are {Log[oldTime], Log[newTime]} for each round. errorProbabilities are for the intervals that are used to
     conclude that the test is the "Same" or "Changed". *)
  testResult[logTimes_, errorProbabilities_, margin_] := ModuleScope[
    times = Exp[Mean[logTimes]];
    count = Length[logTimes];
    If[count < minRounds[errorProbabilities],
      Return[<|
        "Conclusion" -> "Undecided", "Times" -> times, "RemainingRounds" -> minRounds[errorProbabilities] - count|>]
    ];
    differences = #2 - #1 & @@@ logTimes;
    mean = Mean[differences];
    standardDeviation = StandardDeviation[differences];
    intervalsFor[roundCount_, meanDifference_] :=
      confidenceInterval[roundCount, meanDifference, standardDeviation, #] & /@ errorProbabilities;
    undecidedQ[roundCount_, meanDifference_] :=
      intervalConclusion[intervalsFor[roundCount, meanDifference], margin] === "Undecided";
    intervals = intervalsFor[count, mean];

    (* The estimate assumes that the standard deviation stays the same, and that the mean either does too, or approaches
       zero, whichever is conclusive sooner. Quantiles are slow for very large numbers of rounds. *)
    rounds = count + 1;
    While[rounds < 10^5 && undecidedQ[rounds, mean] && undecidedQ[rounds, mean * count / rounds],
      rounds = Ceiling[1.1 * rounds];
    ];
    <|
      "Conclusion" -> intervalConclusion[intervals, margin],
      "Times" -> times,
      "Ratios" -> If[MemberQ[intervals["Changed"], Infinity], {}, Exp[intervals["Changed"]]],
      "RemainingRounds" -> rounds - count|>
  ];

  (* Returns {Log[oldTime], Log[newTime]}, or $Failed if the test does not work with the old code. The old and the new
     code run one right after the other, so that changes in the system load affect both. *)
  timePair[name_, test_, kernels_] := ModuleScope[
    (* Random order, here and in compare, prevents systematic differences between the first and the second. *)
    times = AssociationMap[timeTest[test, kernels[#]] &, RandomSample[{"Old", "New"}]];
    If[times["New"] === $Failed,
      clearProgress[];
      ParallelEvaluate[ReleaseHold[test];, kernels["New"]]; (* This shows the messages, as timeTest hides them. *)
      fail["\"", name, "\" does not work with the new code."];
    ];
    If[times["Old"] === $Failed, $Failed, Log[Lookup[times, {"Old", "New"}]]]
  ];

  selectConclusion[results_, conclusion_] := Select[results, #["Conclusion"] === conclusion &];

  (* Each round launches kernels, and then runs the tests for at least as long, see compare. *)
  remainingTime[undecided_, launchTime_] := Total @ BlockMap[
    Function[{rounds},
      (Last[rounds] - First[rounds]) * (launchTime + Max[
        launchTime,
        $repetitions * Total[Select[undecided, #["RemainingRounds"] >= Last[rounds] &][[All, "Times"]], 2]])],
    Union[{0}, Values[undecided[[All, "RemainingRounds"]]]],
    2,
    1];

  (* Runs rounds of tests until there is a conclusion for each of them, or until an interrupt. Each round uses new
     kernels, because some tests are consistently a few percent slower in some kernels than in others with the same
     code, so repeating them in the same kernels would not average that out. *)
  compare[tests_, commits_, directories_, margin_, errorProbabilities_] := ModuleScope[
    results = AssociationMap[<|"Conclusion" -> "Undecided"|> &, Keys[tests]];
    logTimes = AssociationMap[{} &, Keys[tests]];
    round = 0;
    launchTime = None;
    Catch[
      showStatus["Checking out the commits"];
      KeyValueMap[(stopIfInterrupted[]; addWorktree[directories[#1], #2]) &, commits];
      stopIfInterrupted[];

      (* Building the library now keeps it out of launchTime. *)
      showStatus["Building libSetReplace"];
      launchKernels[Values[directories]];

      While[(undecided = selectConclusion[results, "Undecided"]) =!= <||>,
        stopIfInterrupted[];
        round++;
        updateTerminalSize[];
        If[!$terminalQ, printLine["Round ", round, ", undecided tests: ", Length[undecided]]];
        endTime = If[round == 1, None, AbsoluteTime[] + remainingTime[undecided, launchTime]];
        lines = Replace[resultLines[results, True], Except[{___ ? fitsTerminalQ}] :> resultLines[results]];
        showRoundProgress[activity_] := showProgress @ Join[
          lines,
          {StringJoin[
            $cyanColor, "[", ToString[Length[tests] - Length[undecided]], "/", ToString[Length[tests]], "] Round ",
            ToString[round], ", ", activity,
            If[endTime === None,
              ""
            ,
              If[round <= minRounds[errorProbabilities], ", at least ", ", about "] <>
                formatDuration[endTime - AbsoluteTime[]] <> " left"
            ],
            $endColor]}];

        showRoundProgress["launching kernels"];
        {launchTime, kernels} = AbsoluteTiming @ With[{order = RandomSample[{"Old", "New"}]},
          AssociationThread[order -> launchKernels[Lookup[directories, order]]]
        ];

        (* If only a few tests are left, repeat them more, so that most of the time is not spent launching kernels. This
           averages more groups of $repetitions, instead of making them larger, which would change what is measured. The
           number of groups can't depend on the times in this round, as that would make fast groups more common. *)
        groupCount = If[round == 1,
          1
        ,
          Max[1, Ceiling[launchTime / ($repetitions * Total[undecided[[All, "Times"]], 2])]]
        ];
        logTimePairs = AssociationMap[{} &, Keys[undecided]];
        Do[
          MapIndexed[Function[{name, index},
            stopIfInterrupted[];
            showRoundProgress[StringTemplate["test `1` of `2`: `3`"][First[index], Length[undecided], name]];
            AppendTo[logTimePairs[name], timePair[name, tests[name], kernels]];
          ], Keys[undecided]],
          groupCount * $repetitions];

        KeyValueMap[Function[{name, pairs},
          If[MemberQ[pairs, $Failed],
            results[name] = <|"Conclusion" -> "Failed"|>;
          ,
            AppendTo[logTimes[name], Mean[Min /@ Transpose[#] & /@ Partition[pairs, $repetitions]]];
            results[name] = testResult[logTimes[name], errorProbabilities, margin];
          ];
        ], logTimePairs];
      ];
    ,
      $$interrupt
    ];
    If[$terminalQ, clearProgress[], printLine[""]];
    results
  ];

  formatNumber[number_] := StringDelete[ToString[DecimalForm[N[number], 3]], "." ~~ EndOfString];
  formatTime[time_] := If[time < 1, formatNumber[1000 * time] <> " ms", formatNumber[time] <> " s"];
  formatDuration[seconds_] := With[{rounded = Max[0, Round[seconds]]},
    If[rounded >= 60, ToString[Quotient[rounded, 60]] <> "m ", ""] <> ToString[Mod[rounded, 60]] <> "s"
  ];
  formatPercentage[ratio_] :=
    ToString[DecimalForm[100. * (ratio - 1), {Infinity, 1}, NumberSigns -> {"-", "+"}]] <> "%";
  formatFactor[factor_] := formatNumber[factor] <> "x";

  (* StringPadLeft would truncate longer strings. *)
  padLeft[string_] := StringPadLeft[string, Max[7, StringLength[string]]];

  (* Returns strings for the ratio of times and its confidence interval. Large changes are easier to read as factors.
     Their arrows show if the time went up or down, like the signs of percentages. *)
  formatChange[ratio_, interval_] := Which[
    ratio >= 2, {"\[UpArrow] " <> formatFactor[ratio], formatFactor /@ interval},
    ratio <= 1/2, {"\[DownArrow] " <> formatFactor[1 / ratio], formatFactor /@ Reverse[1 / interval]},
    True, {formatPercentage[ratio], formatPercentage /@ interval}
  ];

  resultLine[name_, result_, color_, nameLength_, showRemainingQ_] := ModuleScope[
    If[!KeyExistsQ[result, "Times"], Return["  " <> name]];
    {change, interval} = formatChange[Divide @@ Reverse[result["Times"]], Lookup[result, "Ratios", {}]];
    StringJoin[
      "  ", StringPadRight[name, nameLength], "  ",
      StringRiffle[padLeft[formatTime[#]] & /@ result["Times"], " -> "], "  ", color, padLeft[change], $endColor,
      If[interval === {}, "", " (" <> StringRiffle[interval, " to "] <> ")"],
      If[showRemainingQ && result["Conclusion"] === "Undecided" && KeyExistsQ[result, "Ratios"],
        StringTemplate[", about `1` round`2`"][
          result["RemainingRounds"], If[result["RemainingRounds"] === 1, "", "s"]]
      ,
        ""
      ]]
  ];

  (* Each of the changed and undecided tests, grouped by conclusion *)
  resultLines[results_, showRemainingQ_ : False] := Catenate @ KeyValueMap[Function[{conclusion, color},
    With[{selected = selectConclusion[results, conclusion]},
      If[selected === <||>,
        {}
      ,
        Join[
          {color <> conclusion <> ":" <> $endColor},
          KeyValueMap[resultLine[#1, #2, color, Max[StringLength[Keys[results]]], showRemainingQ] &, selected],
          {""}]
      ]
    ]
  ], <|"Faster" -> $greenColor, "Slower" -> $redColor, "Undecided" -> $yellowColor|>];

  (* Returns arguments without the flag and its value, and the value. *)
  extractFlag[arguments_, flag_, default_] := Replace[arguments, {
    {before___, flag, value_, after___} :> {{before, after}, value},
    _ :> {arguments, default}
  }];

  main[] := ModuleScope[
    If[!StringQ[$git], fail["Could not find git on the PATH, which is ", Environment["PATH"], "."]];
    arguments = Rest[$ScriptCommandLine];
    {arguments, falsePositiveRate} =
      extractFlag[arguments, "--false-positive-rate" | "-fpr", $defaultFalsePositiveRate];
    {arguments, falseNegativeRate} =
      extractFlag[arguments, "--false-negative-rate" | "-fnr", $defaultFalseNegativeRate];
    unexpectedArguments = Union[Select[arguments, StringStartsQ["-"]], Drop[arguments, UpTo[3]]];
    If[unexpectedArguments =!= {}, fail["Unexpected arguments: ", StringRiffle[unexpectedArguments], ". See --help."]];
    heldTests = Association @ Cases[tests, HoldPattern[name_ -> test_] :> (name -> Hold[test]), {2}];
    errorProbabilities = <|
      "Changed" -> parsePercentage["false positive rate", falsePositiveRate, 100] / Length[heldTests],
      (* A change can only be missed at one of the ends of the interval. *)
      "Same" -> 2 * parsePercentage["false negative rate", falseNegativeRate, 50]|>;

    (* The full name of the branch, as a tag named master would take precedence over it *)
    commits = <|
      "Old" -> commitSHA[If[Length[arguments] >= 1, arguments[[1]], "refs/heads/master"]],
      "New" -> commitSHA[If[Length[arguments] >= 2, arguments[[2]], "HEAD"]]|>;
    targetString = If[Length[arguments] >= 3, arguments[[3]], $defaultTarget];
    margin = Log[1 + parsePercentage["target", targetString, Infinity]];

    KeyValueMap[printLine[#1, ": ", #2] &, commits];
    If[MemberQ[commits, commitSHA["HEAD"]] && gitOutput["status", "--porcelain", "--untracked-files=normal"] =!= "",
      printLine[$yellowColor, "Warning: uncommitted changes are not tested.", $endColor];
    ];
    printLine[""];

    removeStaleWorktrees[];
    parentDirectory = CreateDirectory[FileNameJoin[{$TemporaryDirectory, $directoryName <> ToString[$ProcessID]}]];
    (* These have the same length, because the length of a path can affect performance. *)
    directories = FileNameJoin[{parentDirectory, #}] & /@ <|"Old" -> "old", "New" -> "new"|>;
    results = Internal`WithLocalSettings[
      detectInterrupts[FileNameJoin[{parentDirectory, "interrupted"}]]
    ,
      compare[heldTests, commits, directories, margin, errorProbabilities]
    ,
      (* Windows does not delete libraries while they are loaded. *)
      CloseKernels[];
      (* The shell would print errors if it got the signal after its directory is deleted. *)
      If[Head[$interruptDetector] === OutputStream, Close[$interruptDetector]];
      removeWorktrees[parentDirectory];
    ];

    printLine /@ resultLines[results];
    printLine[
      Length[selectConclusion[results, "Same"]], " of ", Length[results], " tests changed by less than ", targetString,
      "."];
    failed = Keys[selectConclusion[results, "Failed"]];
    If[failed =!= {},
      printLine["Not compared, because they don't work with the old code: ", StringRiffle[failed, ", "], "."];
    ];
    undecided = selectConclusion[results, "Undecided"];
    If[undecided =!= <||>,
      printLine["Interrupted, undecided tests: ", Length[undecided], "."];
      Exit[130];
    ];
  ];

  If[Catch[main[], $$fail] === $Failed, Exit[1]];
,
  Print["Message occurred while running the script. Exiting."];
  Exit[1];
]
