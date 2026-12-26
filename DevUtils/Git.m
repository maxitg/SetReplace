Package["SetReplaceDevUtils`"]

PackageImport["GeneralUtilities`"]

PackageExport["GitExecutable"]
PackageExport["GitProcessEnvironment"]
PackageExport["GitSHAWithDirtyStar"]
PackageExport["CalculateMinorVersionNumber"]

SyntaxInformation[GitExecutable] = {"ArgumentsPattern" -> {}};

SetUsage @ "
GitExecutable[] gives the absolute path of the first git program on the PATH that can be run, or \
Missing['NotFound'] if there is none.
* git is run by this path to work around a RunProcess weed: RunProcess looks in the current directory before the PATH \
and takes a directory, such as ~/git in a notebook started in the home directory, for the program.
";

GitExecutable[] := Replace[
  SelectFirst[
    FileNameJoin[{#, If[$OperatingSystem === "Windows", "git.exe", "git"]}] & /@
      (* drop empty entries: a shell reads them as the current directory, which the workaround avoids *)
      DeleteCases[
        StringSplit[Replace[Environment["PATH"], Except[_String] -> ""], If[$OperatingSystem === "Windows", ";", ":"]],
        ""],
    executableFileQ[#] && runnableQ[#] &,
    Missing["NotFound"]],
  path_String :> ExpandFileName[path]];

(* as a shell does, a file without execute permission is skipped; FileInformation may not give "Permissions" in older
versions, so then the file is used *)
executableFileQ[path_] := FileType[path] === File && Or[
  $OperatingSystem === "Windows",
  Replace[Quiet @ FileInformation[path, "Permissions"], {p_Integer :> BitAnd[p, 8^^111] =!= 0, _ -> True}]];

(* a file is also skipped if it doesn't run as git, as a shell would skip one that the current user can't execute: the
execute bits don't tell, as they include those of other users and groups *)
runnableQ[path_] := MatchQ[
  Quiet @ RunProcess[{ExpandFileName[path], "--version"}, ProcessEnvironment -> GitProcessEnvironment[]],
  KeyValuePattern[{"ExitCode" -> 0, "StandardOutput" -> _String ? (StringStartsQ["git version"])}]];

(* variables such as GIT_DIR, which git sets for hooks and git rebase --exec, would make git read another repository
than the one given with -C (this is the list from git rev-parse --local-env-vars) *)
$localGitEnvironmentVariables = {
  "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT",
  "GIT_OBJECT_DIRECTORY", "GIT_DIR", "GIT_WORK_TREE", "GIT_IMPLICIT_WORK_TREE", "GIT_GRAFT_FILE", "GIT_INDEX_FILE",
  "GIT_NO_REPLACE_OBJECTS", "GIT_REPLACE_REF_BASE", "GIT_PREFIX", "GIT_SHALLOW_FILE", "GIT_COMMON_DIR"};

SyntaxInformation[GitProcessEnvironment] = {"ArgumentsPattern" -> {}};

SetUsage @ "
GitProcessEnvironment[] gives the environment for RunProcess to run git in the repository given with -C.
* It is the current environment without GIT_DIR, GIT_WORK_TREE and the other variables that select a repository.
";

GitProcessEnvironment[] :=
  Association @ DeleteCases[Normal @ GetEnvironment[], Rule[Alternatives @@ $localGitEnvironmentVariables, _]];

General::gitfailed = "git `1` failed in `2` with exit code `3`: `4`";
General::gitnotfound = "Could not run git `1` in `2`, because no git on the PATH, which is `3`, can be run.";
General::gitnotrun = "Could not run `3` `1` in `2`.";

(* gives the output of git, or a Failure for gitMessage *)
runGit[repositoryDirectory_, args___String] := ModuleScope[
  (* run git by its absolute path, to work around the RunProcess weed described in GitExecutable *)
  git = GitExecutable[];
  (* a launch failure is reported by gitMessage *)
  result = If[StringQ[git],
    Quiet @ RunProcess[{git, "-C", repositoryDirectory, args}, ProcessEnvironment -> GitProcessEnvironment[]]
  ,
    $Failed
  ];
  command = <|"Arguments" -> StringRiffle[{args}], "Repository" -> repositoryDirectory|>;
  Which[
    !StringQ[git],
      Failure["GitNotFound", command],
    !AssociationQ[result],
      Failure["GitNotRun", Append[command, "Executable" -> git]],
    result["ExitCode"] =!= 0,
      Failure["GitFailed", Join[
        command, <|"ExitCode" -> result["ExitCode"], "StandardError" -> StringTrim[result["StandardError"]]|>]],
    True,
      StringTrim[result["StandardOutput"]]
  ]
];

gitMessage[function_, Failure["GitNotFound", data_]] :=
  Message[MessageName[function, "gitnotfound"], data["Arguments"], data["Repository"], Environment["PATH"]];

gitMessage[function_, Failure["GitNotRun", data_]] :=
  Message[MessageName[function, "gitnotrun"], data["Arguments"], data["Repository"], data["Executable"]];

gitMessage[function_, Failure["GitFailed", data_]] := Message[
  MessageName[function, "gitfailed"], data["Arguments"], data["Repository"], data["ExitCode"], data["StandardError"]];

SyntaxInformation[GitSHAWithDirtyStar] = {"ArgumentsPattern" -> {repositoryDirectory_}};

FE`Evaluate[FEPrivate`AddSpecialArgCompletion["GitSHAWithDirtyStar" -> {2}]];

SetUsage @ "
GitSHAWithDirtyStar['repositoryDirectory$'] returns the SHA hash of the commit that is currently checked out \
in the Git repository at 'repositoryDirectory$', followed by a '*' character if the working tree is dirty.
* If the git command cannot read the repository, a message is issued, and Missing['NotAvailable'] is returned.
";

GitSHAWithDirtyStar[repositoryDirectory_] := ModuleScope[
  sha = runGit[repositoryDirectory, "rev-parse", "HEAD"];
  (* untracked files make the tree dirty whatever status.showUntrackedFiles is set to *)
  status = If[FailureQ[sha],
    sha
  ,
    runGit[repositoryDirectory, "--no-optional-locks", "status", "--porcelain", "--untracked-files=normal"]
  ];
  Which[
    FailureQ[status], gitMessage[GitSHAWithDirtyStar, status]; Missing["NotAvailable"],
    status === "", sha,
    True, sha <> "*"
  ]
];

SyntaxInformation[CalculateMinorVersionNumber] = {"ArgumentsPattern" -> {repositoryDirectory_, masterBranch_}};

FE`Evaluate[FEPrivate`AddSpecialArgCompletion["CalculateMinorVersionNumber" -> {2, {"master", "main"}}]];

SetUsage @ "
CalculateMinorVersionNumber[repositoryDirectory$, masterBranch$] will calculate a minor version \
derived from the number of commits between the last checkpoint and the masterBranch$. \
The checkpoint is defined in scripts/version.wl.
* If there is no local masterBranch$, origin/masterBranch$ is used.
* If the commits cannot be counted, a message is issued, and Missing['NotAvailable'] is returned.
";

CalculateMinorVersionNumber[repositoryDirectory_, masterBranch_] := ModuleScope[
  checkpoint = Import[FileNameJoin[{repositoryDirectory, "scripts", "version.wl"}]]["Checkpoint"];
  (* full names, so that a tag with the same name is not used; a clone of another branch only has origin/masterBranch *)
  mergeBase = runGit[repositoryDirectory, "merge-base", "HEAD", "refs/heads/" <> masterBranch];
  If[MatchQ[mergeBase, Failure["GitFailed", _]],
    mergeBase = runGit[repositoryDirectory, "merge-base", "HEAD", "refs/remotes/origin/" <> masterBranch];
  ];
  commitCount = If[FailureQ[mergeBase],
    mergeBase
  ,
    runGit[repositoryDirectory, "rev-list", "--count", checkpoint <> ".." <> mergeBase]
  ];
  If[FailureQ[commitCount],
    gitMessage[CalculateMinorVersionNumber, commitCount];
    Missing["NotAvailable"]
  ,
    Max[0, FromDigits[commitCount] - 1]
  ]
];
