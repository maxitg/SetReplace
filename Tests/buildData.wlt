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

      (* The tests use a repository with commits 1-5 and 7 on master, and commit 6 on feature, which branches off at 5.
      Commit 2 adds scripts/version.wl with commit 1 as the checkpoint. The repository has master checked out and an
      untracked file, so it is dirty. Its clone has feature checked out and no local master, and it is clean. The git
      commands here ignore the user's hooks and variables such as GIT_DIR, which git sets for hooks and for
      git rebase --exec. *)
      If[$devUtilsLoadedQ,
        Attributes[withoutGitLink] = {HoldAll};
        withoutGitLink[expr_] := Block[{SetReplaceDevUtils`$GitLinkAvailableQ = False}, expr];

        $gitTestDirectory = CreateDirectory[];
        $gitTestRepository = FileNameJoin[{$gitTestDirectory, "repository"}];
        $gitTestClone = FileNameJoin[{$gitTestDirectory, "clone"}];
        $gitTestHooks = CreateDirectory[FileNameJoin[{$gitTestDirectory, "hooks"}]];
        $gitTestEnvironment = Association @ Select[Normal @ GetEnvironment[], !StringStartsQ[First[#], "GIT_"] &];

        git::failed = "`1` failed: `2`";
        git[args___] := Module[{result},
          result = RunProcess[
            {
              "git",
              "-c", "core.hooksPath=" <> $gitTestHooks,
              "-c", "user.name=SetReplace",
              "-c", "user.email=setreplace@example.com",
              "-c", "commit.gpgsign=false",
              args},
            ProcessEnvironment -> $gitTestEnvironment];
          If[AssociationQ[result] && result["ExitCode"] === 0,
            StringTrim[result["StandardOutput"]]
          ,
            Message[
              git::failed, StringRiffle[{"git", args}], If[AssociationQ[result], result["StandardError"], result]];
            $Failed
          ]
        ];
        (* the messages differ, so that commits 6 and 7 with the same parent and time have different SHAs *)
        commit[n_] := git[
          "-C", $gitTestRepository,
          "commit", "--allow-empty", "--no-verify", "--quiet", "--message=Commit " <> ToString[n]];

        git["init", "--quiet", $gitTestRepository];
        git["-C", $gitTestRepository, "symbolic-ref", "HEAD", "refs/heads/master"];
        commit[1];
        Put[
          <|"Checkpoint" -> git["-C", $gitTestRepository, "rev-parse", "HEAD"]|>,
          FileNameJoin[{CreateDirectory[FileNameJoin[{$gitTestRepository, "scripts"}]], "version.wl"}]];
        git["-C", $gitTestRepository, "add", "scripts/version.wl"];
        Do[commit[n], {n, 2, 5}];
        git["-C", $gitTestRepository, "checkout", "--quiet", "-b", "feature"];
        commit[6];
        git["-C", $gitTestRepository, "checkout", "--quiet", "master"];
        commit[7];
        git["clone", "--quiet", "--origin", "origin", "--branch", "feature", $gitTestRepository, $gitTestClone];
        Put[Null, FileNameJoin[{$gitTestRepository, "untracked.m"}]];

        $gitTestHeadSHA = git["-C", $gitTestRepository, "rev-parse", "HEAD"];
        $gitTestCloneHeadSHA = git["-C", $gitTestClone, "rev-parse", "HEAD"];
        $gitTestEnvironmentToRestore = # -> Replace[Environment[#], $Failed -> None] & /@ {"GIT_DIR", "GIT_WORK_TREE"};
      ];
    ),
    "tests" -> {
      VerificationTest[
        StringMatchQ[$SetReplaceGitSHA, Repeated[HexadecimalCharacter, 40] ~~ Repeated["*", {0, 1}]]
      ],

      If[$devUtilsLoadedQ,
        With[{
            repository = $gitTestRepository,
            clone = $gitTestClone,
            headSHA = $gitTestHeadSHA,
            cloneHeadSHA = $gitTestCloneHeadSHA,
            environmentToRestore = $gitTestEnvironmentToRestore}, {
          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`GitSHAWithDirtyStar[clone],
            cloneHeadSHA
          ],

          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`GitSHAWithDirtyStar[repository],
            headSHA <> "*"
          ],

          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`GitSHAWithDirtyStar[FileNameJoin[{repository, "nonexistent"}]],
            Missing["NotAvailable"]
          ],

          (* GIT_DIR and GIT_WORK_TREE are ignored, so the SHA is that of the clone, not of the repository *)
          VerificationTest[
            Internal`WithLocalSettings[
              SetEnvironment[{"GIT_DIR" -> FileNameJoin[{repository, ".git"}], "GIT_WORK_TREE" -> repository}]
            ,
              withoutGitLink @ SetReplaceDevUtils`GitSHAWithDirtyStar[clone]
            ,
              SetEnvironment[environmentToRestore]
            ],
            cloneHeadSHA
          ],

          (* commits 2, 3, 4, 5, 7 minus 1 *)
          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`CalculateMinorVersionNumber[repository, "master"],
            4
          ],

          (* the clone has no local master, so origin/master is used: commits 2, 3, 4, 5 up to the merge base minus 1 *)
          VerificationTest[
            withoutGitLink @ SetReplaceDevUtils`CalculateMinorVersionNumber[clone, "master"],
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
    "cleanup" -> If[$devUtilsLoadedQ, Quiet @ DeleteDirectory[$gitTestDirectory, DeleteContents -> True]],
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
