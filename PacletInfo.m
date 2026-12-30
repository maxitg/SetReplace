(* ::Package:: *)

Paclet[
  Name -> "SetReplace",
  Version -> "0.3",
  (* To update, also change README.md, and make sure that the Wolfram Engine image in .circleci/config.yml is not older.
     Then follow the comments in CMakeLists.txt and libSetReplace/WolframLanguageAPI.hpp, as the macOS version and the
     LibraryLink headers depend on it. *)
  MathematicaVersion -> "15.0+",
  Description ->
    "SetReplace implements WolframModel and other functions for exploring set and graph rewriting systems.",
  Creator -> "SetReplace contributors",
  URL -> "https://github.com/maxitg/SetReplace",
  License -> "MIT",
  SystemID -> {"MacOSX-x86-64", "MacOSX-ARM64", "Linux-x86-64", "Linux-ARM64", "Windows-x86-64"},
  Extensions -> {
    {"Kernel", Context -> "SetReplace`"},
    {"LibraryLink"}
  }
]
