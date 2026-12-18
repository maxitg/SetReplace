Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["patternLengthBounds"]

patternLengthBounds[Verbatim[HoldPattern][p_List]] :=
  Total[Append[ReleaseHold @ Map[sequencePatternLengthRange, Hold[p], {2}], {0, 0}]];
patternLengthBounds[p_List] := patternLengthBounds[HoldPattern[p]];
patternLengthBounds[Verbatim[Alternatives][patterns__]] := MinMax[patternLengthBounds /@ {patterns}];
patternLengthBounds[(Verbatim[Condition] | Verbatim[PatternTest])[p_, _]] := patternLengthBounds[p];
patternLengthBounds[Verbatim[Pattern][_, obj_]] := patternLengthBounds[obj];
patternLengthBounds[Verbatim[Except][_, p_]] := patternLengthBounds[p];
patternLengthBounds[Verbatim[Verbatim][p_List]] := ConstantArray[Length[p], 2];
patternLengthBounds[_] := {0, Infinity};

(* We need to hold the pattern from now on because sequencePatternLengthRange may be called from inside HoldPattern.
   HoldAllComplete also keeps Evaluate in a held pattern unevaluated, and a held Sequence as one argument. *)

Attributes[sequencePatternLengthRange] := {HoldAllComplete};

(* Here we enumerate all possible WL pattern constructs from https://reference.wolfram.com/language/guide/Patterns.html.
   If a pattern construct has incorrect syntax, we return {Infinity, 0}, which means nothing can be matched. *)

sequencePatternLengthRange[Verbatim[Pattern][_, obj_]] := sequencePatternLengthRange[obj];
sequencePatternLengthRange[Verbatim[Pattern][___]] := {Infinity, 0};

sequencePatternLengthRange[_Blank] := {1, 1};
sequencePatternLengthRange[_BlankSequence] := {1, Infinity};
sequencePatternLengthRange[_BlankNullSequence] := {0, Infinity};
sequencePatternLengthRange[Verbatim[Alternatives][p__]] :=
  MinMax[ReleaseHold @ Map[sequencePatternLengthRange, Hold[{p}], {2}]];
sequencePatternLengthRange[Verbatim[Alternatives][]] := {Infinity, 0}; (* this does not match to anything *)

zeroPreferenceProduct[0, _] := 0;
zeroPreferenceProduct[_, 0] := 0;
zeroPreferenceProduct[a_, b_] := a * b;
zeroPreferenceProduct[{a_, b_}, {c_, d_}] := {zeroPreferenceProduct[a, c], zeroPreferenceProduct[b, d]};

sequencePatternLengthRange[Verbatim[Repeated][p_]] := {Min @ sequencePatternLengthRange[p], Infinity};
sequencePatternLengthRange[Verbatim[RepeatedNull][_]] := {0, Infinity};
(* Only integer and Infinity counts: the matcher doesn't evaluate counts, and matches nothing with other ones, which get
   {Infinity, 0} below. Infinity is a symbol in a held pattern. *)
sequencePatternLengthRange[Verbatim[Repeated][p_, max : _Integer | Infinity | DirectedInfinity[1]]] :=
  zeroPreferenceProduct[{1, max}, sequencePatternLengthRange[p]];
sequencePatternLengthRange[Verbatim[RepeatedNull][p_, max : _Integer | Infinity | DirectedInfinity[1]]] :=
  {0, zeroPreferenceProduct[max, Max @ sequencePatternLengthRange[p]]};
sequencePatternLengthRange[(Verbatim[Repeated] | Verbatim[RepeatedNull])[
    p_, {min_Integer, max : _Integer | Infinity | DirectedInfinity[1]}]] :=
  zeroPreferenceProduct[{min, max}, sequencePatternLengthRange[p]];
sequencePatternLengthRange[(Verbatim[Repeated] | Verbatim[RepeatedNull])[p_, {n_Integer}]] :=
  zeroPreferenceProduct[{n, n}, sequencePatternLengthRange[p]];
sequencePatternLengthRange[Verbatim[Repeated][___]] := {Infinity, 0};
sequencePatternLengthRange[Verbatim[RepeatedNull][___]] := {Infinity, 0};

(* Variable-length sequences are not allowed as a second argument to Except. *)
sequencePatternLengthRange[_Except] := {1, 1};

(* Longest and Shortest keep the lengths of their pattern: they only choose among the ways it matches the same tokens.
   They don't control the event order, which a future EventOrder option will set. *)
sequencePatternLengthRange[Verbatim[Longest][p_] | Verbatim[Longest][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Longest][___]] := {Infinity, 0};
sequencePatternLengthRange[Verbatim[Shortest][p_] | Verbatim[Shortest][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Shortest][___]] := {Infinity, 0};

sequencePatternLengthRange[_OptionsPattern] := {0, Infinity};

sequencePatternLengthRange[(Verbatim[PatternSequence] | Verbatim[OrderlessPatternSequence])[ps___]] :=
  Total[Append[ReleaseHold @ Map[sequencePatternLengthRange, Hold[{ps}], {2}], {0, 0}]];

sequencePatternLengthRange[_Verbatim] := {1, 1};

sequencePatternLengthRange[Verbatim[HoldPattern][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[HoldPattern][___]] := {Infinity, 0};

sequencePatternLengthRange[_KeyValuePattern] := {1, 1};

sequencePatternLengthRange[Verbatim[Condition][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Condition][___]] := {Infinity, 0};

sequencePatternLengthRange[Verbatim[PatternTest][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[PatternTest][___]] := {Infinity, 0};

sequencePatternLengthRange[Verbatim[Optional][p_] | Verbatim[Optional][p_, _]] :=
  {0, Max @ sequencePatternLengthRange[p]};
sequencePatternLengthRange[Verbatim[Optional][___]] := {Infinity, 0};

sequencePatternLengthRange[Verbatim[IgnoringInactive][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[IgnoringInactive][___]] := {Infinity, 0};

sequencePatternLengthRange[Verbatim[Literal][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Literal][___]] := {Infinity, 0};

(* Since we have enumerated all pattern constructs above, this case does not correspond to a pattern.
   However, the completeness of checks above needs to be checked for every new WL version: raise the version here, and
   check that the "Multiset System Pattern Constructs" tests pass. Before that, they pass trivially. *)
sequencePatternLengthRange[_] := If[$VersionNumber <= 15.0, {1, 1}, {0, Infinity}];
