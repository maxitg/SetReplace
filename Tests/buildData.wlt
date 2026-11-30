<|
  "$SetReplaceRootDirectory" -> <|
    "tests" -> {
      VerificationTest[
        FileExistsQ @ $SetReplaceRootDirectory
      ]
    }
  |>,

  "$SetReplaceGitSHA" -> <|
    "tests" -> {
      VerificationTest[
        StringMatchQ[$SetReplaceGitSHA, Repeated[HexadecimalCharacter, 40] ~~ Repeated["*", {0, 1}]]
      ]
    }
  |>,

  "$SetReplaceBuildTime" -> <|
    "tests" -> {
      VerificationTest[
        DateObjectQ @ $SetReplaceBuildTime
      ],

      (* TimeZone -> "UTC" gives "UTC" in Wolfram Language 12.3 and 0. in 15 *)
      VerificationTest[
        $SetReplaceBuildTime["TimeZone"],
        DateObject[{2020, 3, 17, 0, 0, 0}, TimeZone -> "UTC"]["TimeZone"]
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
        DateObject[{2020, 11, 22, 0, 0, 0}, TimeZone -> "UTC"]["TimeZone"]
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
