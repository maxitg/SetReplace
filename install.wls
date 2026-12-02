#!/usr/bin/env wolframscript

(* With --skip-library-build, the paclet gets the libraries that are already in LibraryResources, and libSetReplace is
   not built for this platform. CI uses it to pack the libraries of its build jobs. *)
$arguments = Rest[$ScriptCommandLine];
If[!SubsetQ[{"--skip-library-build"}, $arguments],
  Print["Unknown arguments: ", Complement[$arguments, {"--skip-library-build"}], ". Install failed."];
  Exit[1];
];
$skipLibraryBuildQ = MemberQ[$arguments, "--skip-library-build"];

Check[
  Get[FileNameJoin[{DirectoryName[$InputFileName], "DevUtils", "init.m"}]];
  Off[General::stop];
,
  Print["Message occurred during loading of DevUtils. Build failed."];
  Exit[1];
];

Check[
  If[$skipLibraryBuildQ,
    (* The build info must name a file in the same directory, or the paclet would have no library for this platform. *)
    libraryDirectory = FileNameJoin[{$SetReplaceRoot, "LibraryResources", $SystemID}];
    buildInfo = Quiet @ Check[
      Developer`ReadRawJSONFile[FileNameJoin[{libraryDirectory, "libSetReplaceBuildInfo.json"}]], $Failed];
    libraryFileName = If[AssociationQ[buildInfo], Lookup[buildInfo, "LibraryFileName", None], None];
    If[!StringQ[libraryFileName] || FileNameTake[libraryFileName] =!= libraryFileName ||
        FileType[FileNameJoin[{libraryDirectory, libraryFileName}]] =!= File,
      Print[
        "There is no library for ", $SystemID, ": ", FileNameJoin[{libraryDirectory, "libSetReplaceBuildInfo.json"}],
        " must exist and name a file in the same directory. Install failed."];
      Exit[1];
    ];
  ,
    buildResult = BuildLibSetReplace["Verbose" -> True];
    If[!AssociationQ[buildResult], Exit[1]];
  ];

  packResult = PackSetReplace["Verbose" -> True];
  pacletLocation = packResult["Location"];
  If[!StringQ[pacletLocation], Exit[1]];
,
  Print["Message occurred during packing. Install failed. The installed paclet was not changed."];
  Exit[1];
];

Check[
  previousPaclets = PacletFind["SetReplace"];
  If[previousPaclets =!= {},
    Print["Uninstalling previous SetReplace at ", First[previousPaclets]["Location"]];
    If[FailureQ[PacletUninstall["SetReplace"]],
      Print["Could not uninstall old paclet."];
      Exit[1];
    ];
  ];

  Print["Installing paclet at ", pacletLocation];
  installedPaclet = PacletInstall[pacletLocation];
  If[FailureQ[installedPaclet],
    Print["Could not install new paclet."];
    Exit[1];
  ];

  Print["Paclet installed to ", installedPaclet["Location"]];
,
  Print["Message occurred during installing. Install failed."];
  Exit[1];
];

Print["Install succeeded."];
Exit[0];
