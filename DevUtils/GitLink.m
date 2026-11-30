Package["SetReplaceDevUtils`"]

PackageImport["GeneralUtilities`"]

PackageExport["$GitLinkAvailableQ"]
PackageExport["GitSHAWithDirtyStar"]
PackageExport["InstallGitLink"]
PackageExport["CalculateMinorVersionNumber"]

SetUsage @ "
$GitLinkAvailableQ gets GitLink` and opens the SetReplace repository with it, yields True in case of success and \
False otherwise.
* If $GitLinkAvailableQ is False, the git command is used instead of GitLink.
";

(* unfortunately, owing to a bug in GitLink, GitLink *needs* to be on the $ContextPath or GitRepo objects
end up in the wrong context, since they are generated in a loopback link unqualified *)
(* if GitLink's library cannot be loaded (e.g., GitLink-2019.11.26.01 has no MacOSX-ARM64 library), only the first
Needs fails, so we also check that GitOpen works *)
$GitLinkAvailableQ :=
  TrueQ @ Quiet @ Check[Needs["GitLink`"]; !FailureQ[GitLink`GitOpen[$SetReplaceRoot]], False];

(* variables such as GIT_DIR, which git sets for hooks and git rebase --exec, would make git read another repository
than repositoryDirectory, so runGit removes them (this is the list from git rev-parse --local-env-vars) *)
$localGitEnvironmentVariables = {
  "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT",
  "GIT_OBJECT_DIRECTORY", "GIT_DIR", "GIT_WORK_TREE", "GIT_IMPLICIT_WORK_TREE", "GIT_GRAFT_FILE", "GIT_INDEX_FILE",
  "GIT_NO_REPLACE_OBJECTS", "GIT_REPLACE_REF_BASE", "GIT_PREFIX", "GIT_SHALLOW_FILE", "GIT_COMMON_DIR"};

runGit[repositoryDirectory_, args___String] := ModuleScope[
  environment =
    Association @ DeleteCases[Normal @ GetEnvironment[], Rule[Alternatives @@ $localGitEnvironmentVariables, _]];
  result = Quiet @ RunProcess[{"git", "-C", repositoryDirectory, args}, ProcessEnvironment -> environment];
  If[AssociationQ[result] && result["ExitCode"] === 0, StringTrim[result["StandardOutput"]], $Failed]
];

SyntaxInformation[GitSHAWithDirtyStar] = {"ArgumentsPattern" -> {repositoryDirectory_}};

FE`Evaluate[FEPrivate`AddSpecialArgCompletion["GitSHAWithDirtyStar" -> {2}]];

SetUsage @ "
GitSHAWithDirtyStar['repositoryDirectory$'] returns the SHA hash of the commit that is currently checked on \
for the Git repository at 'repositoryDirectory$'. Unlike the GitSHA function, this will include a '*' character \
if the current working tree is dirty.
";

GitSHAWithDirtyStar[repositoryDirectory_] /; TrueQ[$GitLinkAvailableQ] := ModuleScope[
  repo = GitLink`GitOpen[repositoryDirectory];
  sha = GitLink`GitSHA[repo, repo["HEAD"]];
  cleanQ = AllTrue[# === {} &] @ GitLink`GitStatus[repo];
  If[cleanQ, sha, sha <> "*"]
];

GitSHAWithDirtyStar[repositoryDirectory_] /; !TrueQ[$GitLinkAvailableQ] := ModuleScope[
  sha = runGit[repositoryDirectory, "rev-parse", "HEAD"];
  (* GitLink counts untracked files whatever status.showUntrackedFiles is set to *)
  status =
    runGit[repositoryDirectory, "--no-optional-locks", "status", "--porcelain", "--untracked-files=normal"];
  Which[
    !StringQ[sha] || !StringQ[status], Missing["NotAvailable"],
    status === "", sha,
    True, sha <> "*"
  ]
];

SyntaxInformation[InstallGitLink] = {"ArgumentsPattern" -> {}};

SetUsage @ "
InstallGitLink[] will attempt to install GitLink on the current system (if necessary).
";

InstallGitLink[] := If[PacletFind["GitLink", "Internal" -> All] === {},
  PacletInstall["https://www.wolframcloud.com/obj/maxp1/GitLink-2019.11.26.01.paclet"];
];

SyntaxInformation[CalculateMinorVersionNumber] = {"ArgumentsPattern" -> {repositoryDirectory_, masterBranch_}};

FE`Evaluate[FEPrivate`AddSpecialArgCompletion["GitSHAWithDirtyStar" -> {2, {"master", "main"}}]];

SetUsage @ "
CalculateMinorVersionNumber[repositoryDirectory$, masterBranch$] will calculate a minor version \
derived from the number of commits between the last checkpoint and the masterBranch$. \
The checkpoint is defined in scripts/version.wl.
* If there is no local masterBranch$, origin/masterBranch$ is used.
* If the commits cannot be counted, Missing['NotAvailable'] is returned.
";

CalculateMinorVersionNumber[repositoryDirectory_, masterBranch_] := ModuleScope[
  checkpoint = Import[FileNameJoin[{repositoryDirectory, "scripts", "version.wl"}]]["Checkpoint"];
  commitCount =
    If[TrueQ[$GitLinkAvailableQ], gitLinkCommitCount[repositoryDirectory, checkpoint, masterBranch], $Failed];
  If[!IntegerQ[commitCount], commitCount = gitCommitCount[repositoryDirectory, checkpoint, masterBranch]];
  If[IntegerQ[commitCount], Max[0, commitCount - 1], Missing["NotAvailable"]]
];

(* both count the commits after the checkpoint up to the merge base of HEAD and masterBranch *)

gitLinkCommitCount[repositoryDirectory_, checkpoint_, masterBranch_] := ModuleScope[
  gitRepo = GitLink`GitOpen[repositoryDirectory];
  If[$internalBuildQ, GitLink`GitFetch[gitRepo, "origin"]];
  mergeBase = Quiet @ GitLink`GitMergeBase[gitRepo, "HEAD", masterBranch];
  (* GitRange stays unevaluated (an expression of length 3) if it gets $Failed *)
  commits = If[FailureQ[mergeBase], $Failed, Quiet @ GitLink`GitRange[gitRepo, Except[checkpoint], mergeBase]];
  If[ListQ[commits], Length[commits], $Failed]
];

gitCommitCount[repositoryDirectory_, checkpoint_, masterBranch_] := ModuleScope[
  mergeBase = runGit[repositoryDirectory, "merge-base", "HEAD", masterBranch];
  (* a clone of another branch has origin/masterBranch but no local masterBranch *)
  If[!StringQ[mergeBase], mergeBase = runGit[repositoryDirectory, "merge-base", "HEAD", "origin/" <> masterBranch]];
  commitCount = If[StringQ[mergeBase],
    runGit[repositoryDirectory, "rev-list", "--count", checkpoint <> ".." <> mergeBase]
  ,
    $Failed
  ];
  If[StringQ[commitCount], FromDigits[commitCount], $Failed]
];
