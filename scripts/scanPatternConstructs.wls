#!/usr/bin/env wolframscript

(* Scans all System` symbols for pattern constructs that MultisetSubstitutionSystem needs to know about. Run it for
   every new WL version, as the comment above the version gate at the end of sequencePatternLengthRange in
   Kernel/MultisetSubstitutionSystem.m describes. It takes less than a minute.

   Each symbol s is put into a one-element list pattern HoldPattern[{s[args]}] with many inert argument forms, and the
   pattern is matched against lists of 0 to 4 tokens of several kinds. s[args] is never evaluated. The script reports:
   1. the heads that let one list element match zero or several elements, and whether sequencePatternLengthRange handles
      them explicitly,
   2. the patterns whose matched list lengths are outside the range that inputCountRange computes as if the version gate
      were raised.
   It exits with code 1 if a head from 1. is not handled explicitly.

   Usage: ./scripts/scanPatternConstructs.wls *)

Get[FileNameJoin[{FileNameDrop[$InputFileName, -2], "Kernel", "init.m"}]];
Print["Scanning System` symbols of ", $Version];

inputCountRange = SetReplace`PackageScope`inputCountRange;
lengthRangeSymbol = SetReplace`MultisetSubstitutionSystem`PackagePrivate`sequencePatternLengthRange;

(* Raise the version gate, so that every System` expression that is not handled explicitly gets {1, 1}. *)
With[{s = lengthRangeSymbol}, s[_] := {1, 1}];
If[lengthRangeSymbol[x_ + y_] =!= {1, 1},
  Print["Could not raise the version gate of sequencePatternLengthRange."];
  Exit[2];
];

handledHeads = Union @ Cases[
  Keys @ DownValues[Evaluate[lengthRangeSymbol]] /. Verbatim[Condition][lhs_, _] :> lhs,
  Verbatim[Verbatim][s_Symbol] | Verbatim[Blank][s_Symbol] :> SymbolName[Unevaluated[s]],
  Infinity,
  Heads -> True];

trueQ[___] := True;

argumentForms = {
  Hold[], Hold[_], Hold[__], Hold[___], Hold[x__], Hold[x___], Hold[_.], Hold[x_.], Hold[_Integer], Hold[__Integer],
  Hold[1], Hold[2], Hold[0], Hold["s"], Hold[{}], Hold[{_}], Hold[{__}], Hold[x], Hold[_ -> _], Hold[trueQ], Hold[True],
  Hold[Infinity], Hold[PatternSequence[_, _]],
  Hold[_, 2], Hold[_, 0], Hold[_, Infinity], Hold[_, {0, 2}], Hold[_, {2}], Hold[_, {0}], Hold[_, {1, 3}], Hold[__, 2],
  Hold[__, {0, 2}], Hold[___, {2}], Hold[x__, 2], Hold[_, _], Hold[__, __], Hold[_, __], Hold[__, _], Hold[_, ___],
  Hold[___, _], Hold[x_, x_], Hold[_, 1], Hold[__, 1], Hold[1, _], Hold[1, __], Hold[__, "s"], Hold["s", __],
  Hold[x, __], Hold[__, x], Hold[__, trueQ], Hold[trueQ, __], Hold[_, trueQ], Hold[x__, True], Hold[{_}, {__}],
  Hold[__, {}], Hold[_, _, _], Hold[__, __, __], Hold[_, __, 2], Hold[__, 2, 3], Hold[x, _, __], Hold[_, _, _, _]};

tokenLists = {
  {1, 2, 3, 4}, {a, b, c, d}, {a, a, a, a}, {"a", "b", "c", "d"}, {{1}, {2}, {3}, {4}}, {{}, {}, {}, {}},
  {1 -> 2, 3 -> 4, 5 -> 6, 7 -> 8}, {1, a, "b", {2}}};

matchedLengths[pattern_] := Union @ Flatten @ Table[
  If[TrueQ @ MatchQ[Take[tokens, n], pattern], n, Nothing], {tokens, tokenLists}, {n, 0, 4}];

rangeQ[range_] := MatchQ[range, {Repeated[_Integer ? NonNegative | Infinity, {2}]}];
tooNarrowQ[lengths_, range_] := !rangeQ[range] || Min[lengths] < First[range] || Max[lengths] > Last[range];

patternString[pattern_] :=
  Extract[pattern, {1, 1}, Function[element, ToString[Unevaluated[element], InputForm], HoldAll]];

names = Names["System`*"];
multiElementHeads = {};
tooNarrowPatterns = {};
timedOutPatterns = {};

Do[
  With[{heldSymbol = ToExpression["System`" <> names[[i]], InputForm, Hold]},
    If[MatchQ[heldSymbol, Hold[_Symbol]],
      Do[
        With[{pattern = Replace[{heldSymbol, arguments}, {Hold[s_], Hold[args___]} :> HoldPattern[{s[args]}]]},
          With[{lengths = Quiet @ TimeConstrained[MemoryConstrained[matchedLengths[pattern], 10^8, $Aborted], 5]},
            Which[
              lengths === $Aborted,
                AppendTo[timedOutPatterns, patternString[pattern]],
              lengths =!= {},
                If[lengths =!= {1}, AppendTo[multiElementHeads, names[[i]]]];
                With[{range = Quiet @ inputCountRange[pattern]},
                  If[tooNarrowQ[lengths, range],
                    AppendTo[tooNarrowPatterns, names[[i]] -> {patternString[pattern], lengths, range}]
                  ]
                ]
            ]
          ]
        ],
        {arguments, argumentForms}
      ]
    ]
  ];
  If[Mod[i, 1000] == 0, Print["Scanned ", i, " of ", Length[names], " symbols"]],
  {i, Length[names]}
];

unhandledHeads = Complement[multiElementHeads, handledHeads];

Print[];
Print["Heads that sequencePatternLengthRange handles explicitly (", Length[handledHeads], "):"];
Print["   ", StringRiffle[handledHeads, ", "]];

Print[];
Print["1. Heads that let one list element match zero or several elements (", Length[Union[multiElementHeads]], "):"];
Print["   ", StringRiffle[Union[multiElementHeads], ", "]];
Print["   Not handled explicitly by sequencePatternLengthRange: ",
  If[unhandledHeads === {}, "none", StringRiffle[unhandledHeads, ", "]]];

Print[];
Print["2. Patterns whose matched lengths are outside the computed range (", Length[tooNarrowPatterns], "), by head:"];
KeyValueMap[
  Function[{head, records},
    Print["   ", head, " (", Length[records], "), for example:"];
    Scan[Print["     {", #[[1]], "} matched ", #[[2]], ", computed ", #[[3]]] &, Take[records, UpTo[3]]]],
  GroupBy[tooNarrowPatterns, First -> Last]];

If[timedOutPatterns =!= {},
  Print[];
  Print["Patterns that timed out or ran out of memory: ", StringRiffle[timedOutPatterns, ", "]];
];

Exit[If[unhandledHeads === {}, 0, 1]];
