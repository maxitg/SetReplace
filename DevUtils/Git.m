Package["SetReplaceDevUtils`"]

PackageImport["GeneralUtilities`"]

PackageExport["GitProcessEnvironment"]
PackageExport["GitSHAWithDirtyStar"]
PackageExport["CalculateMinorVersionNumber"]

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

runGit[repositoryDirectory_, args___String] := ModuleScope[
  result =
    Quiet @ RunProcess[{"git", "-C", repositoryDirectory, args}, ProcessEnvironment -> GitProcessEnvironment[]];
  If[AssociationQ[result] && result["ExitCode"] === 0, StringTrim[result["StandardOutput"]], $Failed]
];

SyntaxInformation[GitSHAWithDirtyStar] = {"ArgumentsPattern" -> {repositoryDirectory_}};

FE`Evaluate[FEPrivate`AddSpecialArgCompletion["GitSHAWithDirtyStar" -> {2}]];

SetUsage @ "
GitSHAWithDirtyStar['repositoryDirectory$'] returns the SHA hash of the commit that is currently checked out \
in the Git repository at 'repositoryDirectory$', followed by a '*' character if the working tree is dirty.
* If the git command cannot read the repository, Missing['NotAvailable'] is returned.
";

GitSHAWithDirtyStar[repositoryDirectory_] := ModuleScope[
  sha = runGit[repositoryDirectory, "rev-parse", "HEAD"];
  (* untracked files make the tree dirty whatever status.showUntrackedFiles is set to *)
  status =
    runGit[repositoryDirectory, "--no-optional-locks", "status", "--porcelain", "--untracked-files=normal"];
  Which[
    !StringQ[sha] || !StringQ[status], Missing["NotAvailable"],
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
* If the commits cannot be counted, Missing['NotAvailable'] is returned.
";

CalculateMinorVersionNumber[repositoryDirectory_, masterBranch_] := ModuleScope[
  checkpoint = Import[FileNameJoin[{repositoryDirectory, "scripts", "version.wl"}]]["Checkpoint"];
  (* full names, so that a tag with the same name is not used; a clone of another branch only has origin/masterBranch *)
  mergeBase = runGit[repositoryDirectory, "merge-base", "HEAD", "refs/heads/" <> masterBranch];
  If[!StringQ[mergeBase],
    mergeBase = runGit[repositoryDirectory, "merge-base", "HEAD", "refs/remotes/origin/" <> masterBranch];
  ];
  commitCount = If[StringQ[mergeBase],
    runGit[repositoryDirectory, "rev-list", "--count", checkpoint <> ".." <> mergeBase]
  ,
    $Failed
  ];
  If[StringQ[commitCount], Max[0, FromDigits[commitCount] - 1], Missing["NotAvailable"]]
];
