(* Adds the names of the System` symbols of the running WL version to Kernel/knownSystemSymbols.txt. PatternLengthBounds
   counts a System` symbol missing from that list as any number of elements, on its own and as the innermost head of an
   expression, as it might be a pattern construct, and the "PatternLengthBounds Pattern Constructs" tests only check the
   symbols in the list.
   So after adding the names of a new version, run these tests on it, and handle its new pattern constructs in
   Kernel/PatternLengthBounds.m.
   In a new user base, start a kernel once before running this, as the names it adds stay in the list: the first start
   in a new user base creates System` symbols that later fresh kernels don't have, a WL weed, e.g., NearestFailure.
   Run it with WolframKernel -noinit -script scripts/updateKnownSystemSymbols.wls, as init.m files, which wolframscript
   runs, can create System` symbols as well. *)

If[!MemberQ[$CommandLine, "-noinit"],
  Print["Run this with WolframKernel -noinit -script, so that init.m files don't add System` symbols."];
  Exit[1]];

(* Read first, as loading packages creates such symbols as well, and with only System` on the context path, as Names
   gives the full name of a System` symbol that another context shadows *)
$newNames = Block[{$ContextPath = {"System`"}}, Names["System`*"]];

(* Characters outside of ASCII, such as \[FormalA], as the hexadecimal escapes of InputForm, which any WL version can
   decode, even if it doesn't know the character *)
escapeName[name_] := StringReplace[name, character : RegularExpression["[^ -~]"] :> With[{
    code = First @ ToCharacterCode @ character},
  If[code < 16^4, "\\:" <> IntegerString[code, 16, 4], "\\|" <> IntegerString[code, 16, 6]]]];

$file = FileNameJoin[{DirectoryName[$InputFileName, 2], "Kernel", "knownSystemSymbols.txt"}];

(* Names of earlier versions stay, so that older versions keep exact bounds. *)
$oldNames = If[FileExistsQ[$file], ReadList[$file, String], {}];
$names = Union[$oldNames, escapeName /@ $newNames];

Export[$file, StringRiffle[$names, "\n"] <> "\n", "String"];
Print["Added ", Length[$names] - Length[$oldNames], " names from ", $Version, " to ", $file, "."];
