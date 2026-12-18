<|
  "PatternLengthBounds" -> <|
    "init" -> (
      Global`patternLengthBounds = SetReplace`PackageScope`patternLengthBounds;
    ),
    "tests" -> {
      VerificationTest[patternLengthBounds[#1], #2] & @@@ {
        {{x_, y_.}, {1, 2}},
        {{Longest[x__, 1], Shortest[y_, 2]}, {2, Infinity}},
        {{Repeated[_, {0, 2}], RepeatedNull[_, {3}]}, {3, 5}},
        {{Repeated[_, {2, Infinity}], RepeatedNull[_, Infinity]}, {2, Infinity}},
        {HoldPattern[{Repeated[_, {2, Infinity}], RepeatedNull[_, Infinity]}], {2, Infinity}},
        (* The matcher matches nothing with a count that is not an integer or Infinity. *)
        {HoldPattern[{Repeated[_, 1 + 1]}], {Infinity, 0}},
        {{IgnoringInactive[_], IgnoringInactive[__]}, {2, Infinity}},
        {{Literal[x__]}, {1, Infinity}}},

      (* The bounds are inferred without evaluating the pattern. *)
      VerificationTest[Block[{evaluationCount = 0}, patternLengthBounds[#]; evaluationCount], 0] & /@ {
        HoldPattern[{Longest[Evaluate[++evaluationCount], 1]}],
        HoldPattern[{Optional[Evaluate[++evaluationCount]]}],
        HoldPattern[{IgnoringInactive[Evaluate[++evaluationCount]]}],
        HoldPattern[{Literal[Evaluate[++evaluationCount]]}],
        HoldPattern[{Repeated[_, ++evaluationCount]}],
        HoldPattern[{RepeatedNull[_, {++evaluationCount}]}],
        HoldPattern[{Repeated[_, {++evaluationCount, 2}]}],
        HoldPattern[{RepeatedNull[_, {0, ++evaluationCount}]}]},

      (* Fails on WL versions newer than the version gate in patternSequenceLengthBounds, as a reminder to raise it and
         to check the "PatternLengthBounds Pattern Constructs" tests there. *)
      VerificationTest[patternLengthBounds[{v[a_], v[b_]}], {2, 2}]
    }
  |>,
  "PatternLengthBounds Pattern Constructs" -> <|
    "init" -> (
      Global`patternLengthBounds = SetReplace`PackageScope`patternLengthBounds;

      (* Compare the computed bounds with the pattern matcher for every System` symbol s, in {s[args]} and
         {s[_], s[args]}. A violation shows the pattern, the list lengths the matcher matched and the bounds computed
         for it. On WL versions newer than the version gate, symbols that are not handled as patterns get
         {0, Infinity}, so this only checks a version once the gate is raised. *)
      trueQ[___] := True;
      $patternArgumentForms = {
        Hold[], Hold[_], Hold[__], Hold[___], Hold[x__], Hold[x___], Hold[_.], Hold[x_.], Hold[_Integer],
        Hold[__Integer], Hold[1], Hold[2], Hold[0], Hold["s"], Hold[{}], Hold[{_}], Hold[{__}], Hold[x], Hold[_ -> _],
        Hold[trueQ], Hold[True], Hold[Infinity], Hold[PatternSequence[_, _]], Hold[_, 2], Hold[_, 0], Hold[_, Infinity],
        Hold[_, {0, 2}], Hold[_, {2}], Hold[_, {0}], Hold[_, {1, 3}], Hold[__, 2], Hold[__, {0, 2}], Hold[___, {2}],
        Hold[x__, 2], Hold[_, _], Hold[__, __], Hold[_, __], Hold[__, _], Hold[_, ___], Hold[___, _], Hold[x_, x_],
        Hold[_, 1], Hold[__, 1], Hold[1, _], Hold[1, __], Hold[__, "s"], Hold["s", __], Hold[x, __], Hold[__, x],
        Hold[__, trueQ], Hold[trueQ, __], Hold[_, trueQ], Hold[x__, True], Hold[{_}, {__}], Hold[__, {}],
        Hold[_, _, _], Hold[__, __, __], Hold[_, __, 2], Hold[__, 2, 3], Hold[x, _, __], Hold[_, _, _, _],
        Hold[Integer], Hold[Symbol], Hold[String], Hold[List], Hold[Rule]};
      $contextArgumentForms = {
        Hold[], Hold[_], Hold[__], Hold[___], Hold[x__], Hold[_.], Hold[1], Hold[{}], Hold[trueQ], Hold[True],
        Hold[PatternSequence[_, _]], Hold[_, 2], Hold[_, {0, 2}], Hold[__, 2], Hold[_, _], Hold[__, __], Hold[__, 1],
        Hold[1, __], Hold[__, trueQ], Hold[x__, True], Hold[_, _, _], Hold[{__}, {3}]};
      (* HoldAllComplete keeps s[args] unevaluated, even for Evaluate and Sequence. *)
      $patternContexts = {
        {Function[{h, e}, HoldPattern[{e}], HoldAllComplete], $patternArgumentForms},
        {Function[{h, e}, HoldPattern[{h[_], e}], HoldAllComplete], $contextArgumentForms}};
      $patternTokenLists = {
        {1, 2, 3, 4}, {a, b, c, d}, {a, a, a, a}, {"a", "b", "c", "d"}, {{1}, {2}, {3}, {4}}, {{}, {}, {}, {}},
        {1 -> 2, 3 -> 4, 5 -> 6, 7 -> 8}, {1, a, "b", {2}}};
      matchedListLengths[pattern_] := Quiet @ TimeConstrained[
        MemoryConstrained[
          Union @ Flatten @ Table[
            If[TrueQ @ MatchQ[Take[tokens, n], pattern], n, Nothing], {tokens, $patternTokenLists}, {n, 0, 4}],
          10^8,
          $Aborted],
        5];
      patternBoundsViolation[pattern_] := With[{
          lengths = matchedListLengths[pattern], bounds = Quiet @ patternLengthBounds[pattern]},
        If[lengths === $Aborted || lengths =!= {} && (Min[lengths] < First[bounds] || Max[lengths] > Last[bounds]),
          <|"Pattern" -> Extract[pattern, {1}, HoldForm], "MatchedLengths" -> lengths, "ComputedBounds" -> bounds|>
        ,
          Nothing
        ]
      ];
      symbolPatternBoundsViolations[name_String] := With[{
          heldSymbol = ToExpression["System`" <> name, InputForm, Hold]},
        patternBoundsViolation /@ Flatten[
          Table[
            Replace[{heldSymbol, arguments}, {Hold[s_], Hold[args___]} :> context[[1]][s, s[args]]],
            {context, $patternContexts},
            {arguments, context[[2]]}],
          1]
      ];
    ),
    "tests" -> {
      (* One test per System` symbol, so that a failure names the construct. Each check is skipped before WL 15 because
         of a WL 12.3 bug: its subkernels die here, mostly while testing Condition. The tests stay, as test.wls reports
         a group without tests as failed on 12.3. #769 removes the skip when it moves CI to WL 15.0. *)
      With[{name = #}, VerificationTest[If[$VersionNumber < 15, {}, symbolPatternBoundsViolations[name]], {}]] & /@
        Select[Names["System`*"], MatchQ[ToExpression["System`" <> #, InputForm, Hold], Hold[_Symbol]] &]
    }
  |>
|>
