Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["PatternLengthBounds"]

PackageScope["$knownSystemSymbols"]
PackageScope["$unknownSystemSymbols"]

(* Documentation *)

SetUsage @ "
PatternLengthBounds[pattern$] gives a lower and an upper bound {min$, max$} on the Length of the expressions that \
match pattern$.
";

(* SyntaxInformation *)
SyntaxInformation[PatternLengthBounds] = {"ArgumentsPattern" -> {pattern_}};

(* main, first, as the argument count check would evaluate parts of an argument that the caller keeps unevaluated *)
PatternLengthBounds[pattern_] := If[unknownSystemSymbolFreeQ[pattern], patternLengthBounds[pattern], {0, Infinity}];

(* Argument count *)
PatternLengthBounds[args___] := 0 /;
  !Developer`CheckArgumentCount[PatternLengthBounds[args], 1, 1] && False;

(* Implementation *)

(* Held, so that no part of the pattern evaluates, even if the caller keeps the pattern unevaluated. *)
Attributes[patternLengthBounds] = {HoldAllComplete};

patternLengthBounds[Verbatim[HoldPattern][p_List]] :=
  Total[Append[ReleaseHold @ Map[patternSequenceLengthBounds, Hold[p], {2}], {0, 0}]];
patternLengthBounds[Verbatim[HoldPattern][p_]] := patternLengthBounds[p];
patternLengthBounds[p_List] := patternLengthBounds[HoldPattern[p]];
patternLengthBounds[Verbatim[Alternatives][patterns__]] :=
  MinMax[ReleaseHold @ Map[patternLengthBounds, Hold[{patterns}], {2}]];
(* Condition can have several tests, which all have to hold. *)
patternLengthBounds[Verbatim[Condition][p_, __] | Verbatim[PatternTest][p_, _]] := patternLengthBounds[p];
patternLengthBounds[Verbatim[Pattern][_, obj_]] := patternLengthBounds[obj];
patternLengthBounds[Verbatim[Except][_, p_]] := patternLengthBounds[p];
patternLengthBounds[Verbatim[Verbatim][p_List]] := ConstantArray[Length[Unevaluated[p]], 2];
patternLengthBounds[_] := {0, Infinity};

(* patternSequenceLengthBounds holds the pattern as well, because it may be called from inside HoldPattern.
   HoldAllComplete also keeps Evaluate in a held pattern unevaluated, and a held Sequence as one argument. *)

Attributes[patternSequenceLengthBounds] := {HoldAllComplete};

(* Here we enumerate all possible WL pattern constructs from https://reference.wolfram.com/language/guide/Patterns.html.
   If a pattern construct has incorrect syntax, we return {Infinity, 0}, as if it matched nothing. The matcher gives a
   message for it and matches it to itself, which we treat as a weed. *)

patternSequenceLengthBounds[Verbatim[Pattern][_, obj_]] := patternSequenceLengthBounds[obj];
patternSequenceLengthBounds[Verbatim[Pattern][___]] := {Infinity, 0};

patternSequenceLengthBounds[_Blank] := {1, 1};
patternSequenceLengthBounds[_BlankSequence] := {1, Infinity};
patternSequenceLengthBounds[_BlankNullSequence] := {0, Infinity};
patternSequenceLengthBounds[Verbatim[Alternatives][p__]] :=
  MinMax[ReleaseHold @ Map[patternSequenceLengthBounds, Hold[{p}], {2}]];
patternSequenceLengthBounds[Verbatim[Alternatives][]] := {Infinity, 0}; (* this does not match to anything *)

zeroPreferenceProduct[0, _] := 0;
zeroPreferenceProduct[_, 0] := 0;
zeroPreferenceProduct[a_, b_] := a * b;
zeroPreferenceProduct[{a_, b_}, {c_, d_}] := {zeroPreferenceProduct[a, c], zeroPreferenceProduct[b, d]};

patternSequenceLengthBounds[Verbatim[Repeated][p_]] := {Min @ patternSequenceLengthBounds[p], Infinity};
patternSequenceLengthBounds[Verbatim[RepeatedNull][_]] := {0, Infinity};
(* Only non-negative integer and Infinity counts: the matcher doesn't evaluate counts, and other ones are incorrect
   syntax, which gets {Infinity, 0} below. Infinity is a symbol in a held pattern. *)
(* Held, as _Integer also matches unevaluated expressions such as Integer[++c]. *)
Attributes[nonNegativeIntegerQ] = {HoldAllComplete};
nonNegativeIntegerQ[n_] := IntegerQ[Unevaluated[n]] && NonNegative[n];
patternSequenceLengthBounds[Verbatim[Repeated][
    p_, max : _Integer ? nonNegativeIntegerQ | Infinity | DirectedInfinity[1]]] :=
  zeroPreferenceProduct[{1, max}, patternSequenceLengthBounds[p]];
patternSequenceLengthBounds[Verbatim[RepeatedNull][
    p_, max : _Integer ? nonNegativeIntegerQ | Infinity | DirectedInfinity[1]]] :=
  {0, zeroPreferenceProduct[max, Max @ patternSequenceLengthBounds[p]]};
(* An infinite minimum is allowed too: infinitely many repetitions of a pattern that can match nothing match any
   sequence. *)
patternSequenceLengthBounds[(Verbatim[Repeated] | Verbatim[RepeatedNull])[p_, {
    min : _Integer ? nonNegativeIntegerQ | Infinity | DirectedInfinity[1],
    max : _Integer ? nonNegativeIntegerQ | Infinity | DirectedInfinity[1]}]] :=
  zeroPreferenceProduct[{min, max}, patternSequenceLengthBounds[p]];
patternSequenceLengthBounds[(Verbatim[Repeated] | Verbatim[RepeatedNull])[
    p_, {n : _Integer ? nonNegativeIntegerQ | Infinity | DirectedInfinity[1]}]] :=
  zeroPreferenceProduct[{n, n}, patternSequenceLengthBounds[p]];
patternSequenceLengthBounds[Verbatim[Repeated][___]] := {Infinity, 0};
patternSequenceLengthBounds[Verbatim[RepeatedNull][___]] := {Infinity, 0};

(* Variable-length sequences are not allowed as a second argument to Except. *)
patternSequenceLengthBounds[_Except] := {1, 1};

(* Longest and Shortest keep the lengths of their pattern: they only choose among the ways it matches the same tokens.
   They don't control the event order, which a future EventOrder option will set. *)
patternSequenceLengthBounds[Verbatim[Longest][p_] | Verbatim[Longest][p_, _]] := patternSequenceLengthBounds[p];
patternSequenceLengthBounds[Verbatim[Longest][___]] := {Infinity, 0};
patternSequenceLengthBounds[Verbatim[Shortest][p_] | Verbatim[Shortest][p_, _]] := patternSequenceLengthBounds[p];
patternSequenceLengthBounds[Verbatim[Shortest][___]] := {Infinity, 0};

patternSequenceLengthBounds[_OptionsPattern] := {0, Infinity};

patternSequenceLengthBounds[(Verbatim[PatternSequence] | Verbatim[OrderlessPatternSequence])[ps___]] :=
  Total[Append[ReleaseHold @ Map[patternSequenceLengthBounds, Hold[{ps}], {2}], {0, 0}]];

patternSequenceLengthBounds[_Verbatim] := {1, 1};

patternSequenceLengthBounds[Verbatim[HoldPattern][p_]] := patternSequenceLengthBounds[p];
patternSequenceLengthBounds[Verbatim[HoldPattern][___]] := {Infinity, 0};

patternSequenceLengthBounds[_KeyValuePattern] := {1, 1};

patternSequenceLengthBounds[Verbatim[Condition][p_, __]] := patternSequenceLengthBounds[p];
patternSequenceLengthBounds[Verbatim[Condition][___]] := {Infinity, 0};

patternSequenceLengthBounds[Verbatim[PatternTest][p_, _]] := patternSequenceLengthBounds[p];
patternSequenceLengthBounds[Verbatim[PatternTest][___]] := {Infinity, 0};

patternSequenceLengthBounds[Verbatim[Optional][p_] | Verbatim[Optional][p_, _]] :=
  {0, Max @ patternSequenceLengthBounds[p]};
patternSequenceLengthBounds[Verbatim[Optional][___]] := {Infinity, 0};

patternSequenceLengthBounds[Verbatim[IgnoringInactive][p_]] := patternSequenceLengthBounds[p];
patternSequenceLengthBounds[Verbatim[IgnoringInactive][___]] := {Infinity, 0};

patternSequenceLengthBounds[Verbatim[Literal][p_]] := patternSequenceLengthBounds[p];
patternSequenceLengthBounds[Verbatim[Literal][___]] := {Infinity, 0};

(* Other elements match a single element. The "PatternLengthBounds Pattern Constructs" tests check that the constructs
   among the known System` symbols are enumerated above. *)
patternSequenceLengthBounds[_] := {1, 1};

(* A System` symbol that isn't known, such as one added in a later WL version, might be a new pattern construct, or
   change what other parts of the pattern match, wherever it is in the pattern. So a pattern with one anywhere, keys of
   associations included, gets the bounds of any expression. *)
Attributes[unknownSystemSymbolFreeQ] = {HoldAllComplete};
unknownSystemSymbolFreeQ[expr_] :=
  FreeQ[HoldComplete[expr], _Symbol ? unknownSystemSymbolQ | _ ? unknownSystemSymbolKeyQ, {0, Infinity}, Heads -> True];

(* FreeQ enters the values of associations, but not their keys *)
Attributes[unknownSystemSymbolKeyQ] = {HoldAllComplete};
unknownSystemSymbolKeyQ[association_] :=
  AssociationQ[Unevaluated[association]] && !AllTrue[Keys[association, HoldComplete], unknownSystemSymbolFreeQ @@ # &];

(* A structural lookup, as Context and SymbolName would run code that a user attaches to them with upvalues *)
Attributes[unknownSystemSymbolQ] = {HoldAllComplete};
unknownSystemSymbolQ[symbol_] := KeyExistsQ[$unknownSystemSymbols, HoldComplete[symbol]];

(* The names of the System` symbols of WL 15.0, from scripts/updateKnownSystemSymbols.wls, which writes the characters
   outside of ASCII as hexadecimal escapes *)
$knownSystemSymbols = AssociationThread[
  StringReplace[
    ReadList[FileNameJoin[{$packageRoot, "Kernel", "knownSystemSymbols.txt"}], String],
    (* A rule for each escape form, \:xxxx and \|xxxxxx *)
    {"\\:" ~~ code : Repeated[HexadecimalCharacter, {4}] :> FromCharacterCode[FromDigits[code, 16]],
     "\\|" ~~ code : Repeated[HexadecimalCharacter, {6}] :> FromCharacterCode[FromDigits[code, 16]]}] -> True];

(* The System` symbols of the running WL version that aren't known, as keys HoldComplete[symbol]. Built-in symbols,
   pattern constructs among them, exist from the start, so the ones that exist when SetReplace loads are enough. They
   can include stray symbols that WL creates in System`, such as NearestFailure, which only loosens their bounds. Names
   runs with only System` on the context path, as it gives the full name of a System` symbol that another context
   shadows. *)
$unknownSystemSymbols = AssociationMap[
  True &,
  ToExpression["System`" <> #, InputForm, HoldComplete] & /@
    Select[Block[{$ContextPath = {"System`"}}, Names["System`*"]], !KeyExistsQ[$knownSystemSymbols, #] &]];
