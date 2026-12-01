Package["SetReplaceDevUtils`"]

PackageImport["GeneralUtilities`"]

PackageExport["PackSetReplace"]

Options[PackSetReplace] = {
  "RepositoryDirectory" :> $SetReplaceRoot, (* for Git SHAs etc *)
  "SourceDirectory" -> Automatic, (* for WL sources *)
  "LibraryDirectory" -> Automatic, (* for libSetReplace *)
  "MasterBranch" -> "master", (* for calculating the minor version *)
  "OutputDirectory" -> Automatic,
  "Verbose" -> False
};

PackSetReplace::nosources = "There were no .m files in ``.";
PackSetReplace::nolibraries = "There were no library files in ``.";
PackSetReplace::packfailed = "Could not pack paclet from `` into ``.";
PackSetReplace::nopacletinfo = "Paclet info file was not present at ``.";
PackSetReplace::nobuildinfo = "Build info file was not present at ``.";
PackSetReplace::nogit = "Could not get the commit of HEAD, or count the commits from the version checkpoint to the \
merge base of HEAD and `2`, in the Git repository at `1`. Check that git is on the PATH, that `1` is a Git \
repository, and that it has a local branch `2` or a remote-tracking branch origin/`2`. The paclet is built without the \
minor version.";

SyntaxInformation[PackSetReplace] =
  {"ArgumentsPattern" -> {OptionsPattern[]}, "OptionNames" -> Options[PackSetReplace][[All, 1]]};

SetUsage @ "
PackSetReplace[] creates a PacletObject containing the local source and last built library.
* Note that PackSetReplace[] does *not* call BuildLibSetReplace[], unlike the command line scripts.
* The PacletObject represents a .paclet file created on disk.
* 'RepositoryDirectory' defaults to the repository containing DevUtils, but can be set to another directory.
* 'RepositoryDirectory' must be a Git repo, and will be used to obtain the Git SHA hash and minor version number.
* The default location of the .paclet file is within the BuiltPaclets subdirectory of the 'RepositoryDirectory', \
but that can be overriden with the 'OutputDirectory' option.
* The Wolfram Language sources for the paclet are taken from the Kernel subdirectory of 'SourceDirectory'.
* The built libSetReplace libraries are taken from the LibraryResources subdirectory of 'LibraryDirectory'.
* 'SourceDirectory' and 'LibraryDirectory' default to the value of 'RepositoryDirectory'.
* The minor version is derived from the number of commits between the last checkpoint and the 'master' branch,
which can be overriden with the 'MasterBranch' option. The checkpoint is defined in `scripts/version.wl`. The \
git repo is assumed to live at 'RepositoryDirectory'.
* Setting 'Verbose' to True will Print information about the progress of the pack.
";

PackSetReplace[OptionsPattern[]] := ModuleScope[
  UnpackOptions[sourceDirectory, libraryDirectory, repositoryDirectory, masterBranch, outputDirectory, verbose];
  SetAutomatic[outputDirectory, FileNameJoin[{repositoryDirectory, "BuiltPaclets"}]];
  SetAutomatic[libraryDirectory, repositoryDirectory];
  SetAutomatic[sourceDirectory, repositoryDirectory];
  EnsureDirectory[outputDirectory];

  gitSHA = GitSHAWithDirtyStar[repositoryDirectory];
  minorVersionNumber =
    If[StringQ[gitSHA], CalculateMinorVersionNumber[repositoryDirectory, masterBranch], Missing["NotAvailable"]];
  If[IntegerQ[minorVersionNumber],
    pacletInfoFile = createUpdatedPacletInfo[FileNameJoin[{sourceDirectory, "PacletInfo.m"}], minorVersionNumber];
  ,
    Message[PackSetReplace::nogit, repositoryDirectory, masterBranch];
    pacletInfoFile = FileNameJoin[{sourceDirectory, "PacletInfo.m"}];
  ];

  (* JSON has no Missing, so a missing SHA is written as null *)
  buildInfo = <|
    "GitSHA" -> Replace[gitSHA, Except[_String] -> Null], "BuildTime" -> Round[DateList[TimeZone -> "UTC"]]|>;
  tempBuildInfoFile = FileNameJoin[{$DevUtilsTemporaryDirectory, "PacletBuildInfo.json"}];
  Developer`WriteRawJSONFile[tempBuildInfoFile, buildInfo];

  kernelDir = FileNameJoin[{sourceDirectory, "Kernel"}];
  libraryDir = FileNameJoin[{libraryDirectory, "LibraryResources"}];
  If[Length[FileNames["*.m", kernelDir]] == 0, ReturnFailed["nosources", kernelDir]];
  If[Length[FileNames[All, libraryDir, 2]] == 0, ReturnFailed["nolibraries", libraryDir]];
  If[!FileExistsQ[pacletInfoFile], ReturnFailed["nopacletinfo", pacletInfoFile]];
  If[!FileExistsQ[tempBuildInfoFile], ReturnFailed["nobuildinfo", tempBuildInfoFile]];

  fileInputs = {kernelDir, libraryDir, pacletInfoFile, tempBuildInfoFile};

  pacletFileName = CreatePacletArchive[fileInputs, outputDirectory];

  If[StringQ[pacletFileName],
    If[verbose,
      Print["Paclet file written to ", pacletFileName]
    ];
    Return @ PacletObject[File[pacletFileName]]
  ,
    If[verbose, Print["Pack failed."]];
    ReturnFailed["packfailed", sourceDirectory, outputDirectory]
  ]
];

createUpdatedPacletInfo[pacletInfoFilename_, minorVersionNumber_] := ModuleScope[
  pacletInfo = Association @@ Import[pacletInfoFilename];
  (* Version is not a System` symbol in recent Wolfram Language versions, so its context here and in the imported
  file can differ *)
  versionKey = SelectFirst[Keys[pacletInfo], SymbolName[#] === "Version" &];
  versionString = pacletInfo[versionKey] <> "." <> ToString[minorVersionNumber];
  tempFilename = FileNameJoin[{$DevUtilsTemporaryDirectory, "PacletInfo.m"}];
  AppendTo[pacletInfo, versionKey -> versionString];
  Block[{$ContextPath = {"System`", "PacletManager`"}},
    Export[tempFilename, PacletManager`Paclet @@ Normal[pacletInfo]]
  ];
  tempFilename
];
