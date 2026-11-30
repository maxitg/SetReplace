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

runGit[repositoryDirectory_, args___String] := ModuleScope[
  result = Quiet @ RunProcess[{"git", "-C", repositoryDirectory, args}];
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
  status = runGit[repositoryDirectory, "status", "--porcelain", "--untracked-files=normal"];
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
";

CalculateMinorVersionNumber[repositoryDirectory_, masterBranch_] /; TrueQ[$GitLinkAvailableQ] := ModuleScope[
  versionInformation = Import[FileNameJoin[{repositoryDirectory, "scripts", "version.wl"}]];
  gitRepo = GitLink`GitOpen[repositoryDirectory];
  If[$internalBuildQ, GitLink`GitFetch[gitRepo, "origin"]];
  minorVersionNumber = Max[0, Length[GitLink`GitRange[
    gitRepo,
    Except[versionInformation["Checkpoint"]],
    GitLink`GitMergeBase[gitRepo, "HEAD", masterBranch]]] - 1];
  minorVersionNumber
];

CalculateMinorVersionNumber[repositoryDirectory_, masterBranch_] /; !TrueQ[$GitLinkAvailableQ] := ModuleScope[
  versionInformation = Import[FileNameJoin[{repositoryDirectory, "scripts", "version.wl"}]];
  mergeBase = runGit[repositoryDirectory, "merge-base", "HEAD", masterBranch];
  commitCount = If[StringQ[mergeBase],
    runGit[repositoryDirectory, "rev-list", "--count", versionInformation["Checkpoint"] <> ".." <> mergeBase]
  ,
    $Failed
  ];
  If[StringQ[commitCount], Max[0, FromDigits[commitCount] - 1], Missing["NotAvailable"]]
];
