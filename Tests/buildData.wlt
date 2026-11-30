<|
  "$SetReplaceRootDirectory" -> <|
    "tests" -> {
      VerificationTest[
        FileExistsQ @ $SetReplaceRootDirectory
      ]
    }
  |>,

  "$SetReplaceGitSHA" -> <|
    "init" -> (
      (* weed #742: DevUtils use the git command if GitLink does not load. The paclet does not include DevUtils, so with
      --load-installed-paclet (as in CI), they are loaded from the checkout. *)
      $devUtilsPath = FileNameJoin[{Directory[], "DevUtils", "init.m"}];
      If[!MemberQ[$Packages, "SetReplaceDevUtils`"] && FileExistsQ[$devUtilsPath],
        Block[{$ContextPath = {"System`"}}, Get[$devUtilsPath]];
      ];
      $devUtilsLoadedQ = MemberQ[$Packages, "SetReplaceDevUtils`"];

      (* The tests use a repository with six commits, the second of which is the version checkpoint, and a clone of it.
      The repository has an untracked scripts/version.wl, so it is dirty, and the clone is clean. Variables such as
      GIT_DIR, which git sets for git rebase --exec and hooks, are unset so that git uses these repositories. *)
      If[$devUtilsLoadedQ,
        Attributes[withoutGitLink] = {HoldAll};
        withoutGitLink[expr_] := Block[{SetReplaceDevUtils`$GitLinkAvailableQ = False}, expr];
        git[args___] := StringTrim @ RunProcess[{"git", args}, "StandardOutput"];

        $gitEnvironment = Select[Normal @ GetEnvironment[], StringStartsQ[First[#], "GIT_"] &];
        SetEnvironment[Thread[Keys[$gitEnvironment] -> None]];

        $gitTestDirectory = CreateDirectory[];
        $gitTestRepository = FileNameJoin[{$gitTestDirectory, "repository"}];
        $gitTestClone = FileNameJoin[{$gitTestDirectory, "clone"}];
        git["init", "--quiet", $gitTestRepository];
        Do[
          git[
            "-C", $gitTestRepository,
            "-c", "user.name=SetReplace",
            "-c", "user.email=setreplace@example.com",
            "-c", "commit.gpgsign=false",
            "commit", "--allow-empty", "--no-verify", "--quiet", "--message=Test"]
        ,
          6
        ];
        git["clone", "--quiet", $gitTestRepository, $gitTestClone];
        $gitTestHeadSHA = git["-C", $gitTestRepository, "rev-parse", "HEAD"];
        Put[
          <|"Checkpoint" -> git["-C", $gitTestRepository, "rev-parse", "HEAD~4"]|>,
          FileNameJoin[{CreateDirectory[FileNameJoin[{$gitTestRepository, "scripts"}]], "version.wl"}]];
      ];
    ),
    "tests" -> {
      VerificationTest[
        StringMatchQ[$SetReplaceGitSHA, Repeated[HexadecimalCharacter, 40] ~~ Repeated["*", {0, 1}]]
      ],

      If[$devUtilsLoadedQ,
        With[{repository = $gitTestRepository, clone = $gitTestClone, headSHA = $gitTestHeadSHA}, {
          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`GitSHAWithDirtyStar[clone],
            headSHA
          ],

          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`GitSHAWithDirtyStar[repository],
            headSHA <> "*"
          ],

          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`GitSHAWithDirtyStar[FileNameJoin[{repository, "nonexistent"}]],
            Missing["NotAvailable"]
          ],

          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`CalculateMinorVersionNumber[repository, "HEAD"],
            3
          ],

          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`CalculateMinorVersionNumber[repository, "nonexistent"],
            Missing["NotAvailable"]
          ]
        }]
      ,
        {}
      ]
    },
    "cleanup" -> If[$devUtilsLoadedQ,
      SetEnvironment[$gitEnvironment];
      Quiet @ DeleteDirectory[$gitTestDirectory, DeleteContents -> True];
    ],
    "options" -> <|"Parallel" -> False|>
  |>,

  "$SetReplaceBuildTime" -> <|
    "tests" -> {
      VerificationTest[
        DateObjectQ @ $SetReplaceBuildTime
      ],

      (* TimeZone -> "UTC" gives "UTC" in Wolfram Language 12.3 and 0. in 15 *)
      VerificationTest[
        $SetReplaceBuildTime["TimeZone"],
        DateObject[TimeZone -> "UTC"]["TimeZone"]
      ],

      (* could not be built in the future *)
      VerificationTest[
        $SetReplaceBuildTime < Now
      ],

      (* could not be built before $SetReplaceBuildTime was implemented *)
      VerificationTest[
        DateObject[{2020, 3, 17, 0, 0, 0}, TimeZone -> "UTC"] < $SetReplaceBuildTime
      ]
    }
  |>,

  "$SetReplaceLibraryPath" -> <|
    "tests" -> {
      VerificationTest[
        StringQ @ $SetReplaceLibraryPath
      ],

      VerificationTest[
        FileExistsQ @ $SetReplaceLibraryPath
      ]
    }
  |>,

  "$SetReplaceLibraryBuildTime" -> <|
    "tests" -> {
      VerificationTest[
        DateObjectQ @ $SetReplaceLibraryBuildTime
      ],

      (* TimeZone -> "UTC" gives "UTC" in Wolfram Language 12.3 and 0. in 15 *)
      VerificationTest[
        $SetReplaceLibraryBuildTime["TimeZone"],
        DateObject[TimeZone -> "UTC"]["TimeZone"]
      ],

      (* could not be built in the future *)
      VerificationTest[
        $SetReplaceLibraryBuildTime < Now
      ],

      (* could not be built before $SetReplaceLibraryBuildTime was implemented *)
      VerificationTest[
        DateObject[{2020, 11, 22, 0, 0, 0}, TimeZone -> "UTC"] < $SetReplaceLibraryBuildTime
      ]
    }
  |>
|>
