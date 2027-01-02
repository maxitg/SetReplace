<|
  "PatternLengthBounds" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];
      (* Bounds between the true ones and the looser ones that the implementation gives for now, so that the tests keep
         passing once the bounds get tighter *)
      boundsBetween[{trueMin_, trueMax_}, {looseMin_, looseMax_}] :=
        {min_ /; looseMin <= min <= trueMin, max_ /; trueMax <= max <= looseMax};
      (* Bounds that match nothing, in any of the forms that adding {Infinity, 0} to other bounds gives *)
      noMatchBounds = {min : _Integer ? NonNegative | Infinity, max : _Integer ? NonNegative | Infinity} /;
        min === Infinity || min > max;
      definedSymbolQ = Function[
        symbol,
        AtomQ[Unevaluated[symbol]] && !MemberQ[Attributes[Unevaluated[symbol]], Temporary] && AnyTrue[
          {Attributes, OwnValues, DownValues, UpValues, SubValues, FormatValues, NValues, DefaultValues, Options,
           Messages, SyntaxInformation},
          #[Unevaluated[symbol]] =!= {} &],
        HoldAllComplete];
    ),
    "tests" -> {
      (* Symbol Leak *)
      testSymbolLeak[PatternLengthBounds[{x_, y__, z___}]],

      (* Argument count *)
      testUnevaluated[PatternLengthBounds[], {PatternLengthBounds::argx}],
      testUnevaluated[PatternLengthBounds[{_}, {_}], {PatternLengthBounds::argx}],

      (* Patterns of lists, and constructs around them *)
      VerificationTest[PatternLengthBounds[#1], #2] & @@@ {
        {{}, {0, 0}},
        {{_, __, ___}, {2, Infinity}},
        {{f[x__], 1, "s"}, {3, 3}},
        {{Alternatives[]}, {Infinity, 0}},
        {{_} | {_, _, _}, {1, 3}},
        {{x_} | HoldPattern[{x_, y_}], {1, 2}},
        {x : {_, _}, {2, 2}},
        {{x_} ? (Length[#] > 0 &), {1, 1}},
        {Except[{1, 2}, {a_, b_}] /; a < b, {2, 2}},
        {Condition[{x_, y_}, x > 0, y > 0], {2, 2}},
        {Verbatim[{_, __}], {2, 2}},
        {HoldPattern[{a_, b_} /; a < b], {2, 2}},
        {HoldPattern[x : {_, _}], {2, 2}},
        {HoldPattern[{a_} | {b_, c_}], {1, 2}},
        {HoldPattern[HoldPattern[{_}]], {1, 1}}},

      (* Patterns of other expressions are not supported yet, and get {0, Infinity}, which holds for any expression. *)
      VerificationTest[PatternLengthBounds[#1], boundsBetween[#2, {0, Infinity}], SameTest -> MatchQ] & @@@ {
        {_, {0, Infinity}},
        {x_, {0, Infinity}},
        {__, {0, Infinity}},
        {___, {0, Infinity}},
        {1, {0, 0}},
        {"s", {0, 0}},
        {f[x_], {1, 1}},
        {a_ -> b_, {2, 2}}},

      VerificationTest[PatternLengthBounds[#1], #2] & @@@ {
        {{x_, y_ : 0}, {1, 2}},
        {{Longest[x__, 1], Shortest[y_, 2]}, {2, Infinity}},
        {{Condition[x_, x > 0, x < 5], Condition[y__, True, True]}, {2, Infinity}},
        {{Repeated[_, {0, 2}], RepeatedNull[_, {3}]}, {3, 5}},
        {{Repeated[_, {2, Infinity}], RepeatedNull[_, Infinity]}, {2, Infinity}},
        {{Repeated[___, {Infinity}], RepeatedNull[_ | PatternSequence[], {Infinity, Infinity}]}, {0, Infinity}},
        {HoldPattern[{Repeated[___, {Infinity}], RepeatedNull[___, {Infinity, Infinity}]}], {0, Infinity}},
        {HoldPattern[{Repeated[_, {2, Infinity}], RepeatedNull[_, Infinity]}], {2, Infinity}},
        (* A count that is not a non-negative integer or Infinity is incorrect syntax. *)
        {HoldPattern[{Repeated[_, 1 + 1]}], {Infinity, 0}},
        {HoldPattern[{Repeated[_, Integer[1]]}], {Infinity, 0}},
        {{Repeated[_, -1]}, {Infinity, 0}},
        {{IgnoringInactive[_], IgnoringInactive[__]}, {2, Infinity}},
        {{Literal[x__]}, {1, Infinity}}},

      (* A list matches nothing if one of its elements matches nothing. *)
      VerificationTest[PatternLengthBounds[#], noMatchBounds, SameTest -> MatchQ] & /@ {
        {Repeated[__, -1], __},
        {RepeatedNull[__, -1], __},
        {RepeatedNull[__, {-1}], __},
        {Repeated[_, {-1, 2}], ___},
        {Repeated[_, {Infinity}], ___},
        {RepeatedNull[_, {0, -1}], ___},
        {Alternatives[], _}},

      (* Looser bounds for now: for Alternatives with a branch that matches nothing, and for an implicit default, which
         can't be omitted in a list, as List has no default value *)
      VerificationTest[PatternLengthBounds[#1], boundsBetween[#2, #3], SameTest -> MatchQ] & @@@ {
        {{_} | {Alternatives[]}, {1, 1}, {0, Infinity}},
        {{x_, y_.}, {2, 2}, {1, 2}}},

      (* The argument is evaluated, as patterns in MatchQ are, unless it is held: the evaluated Sequence takes two
         elements. *)
      VerificationTest[
        {PatternLengthBounds[{a_, Sequence[b_, c_]} /; True],
         PatternLengthBounds[HoldPattern[{a_, Sequence[b_, c_]} /; True]]},
        {{3, 3}, {2, 2}}],

      (* The bounds are inferred without evaluating the pattern. *)
      VerificationTest[Block[{evaluationCount = 0}, PatternLengthBounds[#]; evaluationCount], 0] & /@ {
        HoldPattern[{Longest[Evaluate[++evaluationCount], 1]}],
        HoldPattern[{Optional[Evaluate[++evaluationCount]]}],
        HoldPattern[{IgnoringInactive[Evaluate[++evaluationCount]]}],
        HoldPattern[{Literal[Evaluate[++evaluationCount]]}],
        HoldPattern[{Repeated[_, ++evaluationCount]}],
        HoldPattern[{Repeated[_, {++evaluationCount}]}],
        HoldPattern[{RepeatedNull[_, {++evaluationCount}]}],
        HoldPattern[{Repeated[_, {++evaluationCount, 2}]}],
        HoldPattern[{RepeatedNull[_, {0, ++evaluationCount}]}],
        HoldPattern[{Repeated[_, Integer[++evaluationCount]]}],
        HoldPattern[{RepeatedNull[_, Integer[++evaluationCount]]}],
        HoldPattern[{Repeated[_, {Integer[++evaluationCount]}]}],
        HoldPattern[{RepeatedNull[_, {Integer[++evaluationCount], 2}]}],
        HoldPattern[{Repeated[_, {0, Integer[++evaluationCount]}]}],
        HoldPattern[{++evaluationCount} | {++evaluationCount, ++evaluationCount}],
        HoldPattern[x : Verbatim[{++evaluationCount}] /; ++evaluationCount > 0]},

      (* Nor the parts of an argument that the caller keeps unevaluated *)
      List @@ Map[
        Function[
          pattern,
          VerificationTest[
            Block[{evaluationCount = 0}, PatternLengthBounds[Unevaluated[pattern]]; evaluationCount], 0],
          HoldAllComplete],
        HoldComplete[
          Evaluate[++evaluationCount],
          {Evaluate[++evaluationCount]},
          {Repeated[_, {++evaluationCount}]} /; True,
          {++evaluationCount, ++evaluationCount} /; True,
          {x_, ++evaluationCount} ? ListQ,
          x : {++evaluationCount},
          Except[{++evaluationCount}, {++evaluationCount}],
          {++evaluationCount} | {++evaluationCount, ++evaluationCount},
          Verbatim[{++evaluationCount, ++evaluationCount}],
          (x : Verbatim[{++evaluationCount}] | {++evaluationCount}) /; True]],

      (* A Sequence that the caller keeps unevaluated is one argument. *)
      VerificationTest[PatternLengthBounds[Unevaluated[Sequence[1, 2]]], {_, _}, SameTest -> MatchQ],

      (* Elements that aren't pattern constructs match one element each, if they have no System` symbols that aren't
         known *)
      VerificationTest[PatternLengthBounds[#1], #2] & @@@ {
        {{v[a_], v[b_]}, {2, 2}},
        {{1, "s", 2.5, x, {}, {_, __}}, {6, 6}},
        {{f[1][x_], _[y__], (h : _)[z___]}, {3, 3}},
        {HoldPattern[{Map[f][x_], Composition[f, g][y__], Blank, BlankSequence}], {4, 4}},
        {HoldPattern[{Symbol["name"][x_]}], {1, 1}},
        {{x_ + y_, z_ ^ 2, a_ -> b_, Hold[c__], Infinity}, {5, 5}},
        {First @ ToPatternRules[{{1, 2}, {2, 3}} -> {{1, 3}}], {2, 2}}},

      (* A pattern with a System` symbol that isn't known anywhere gets the bounds of any expression, as the symbol
         might be a pattern construct of a later WL version, or change what other parts of the pattern match. These are
         the intended bounds, not loose ones that may get tighter. The symbol is created for the test, as every System`
         symbol of the running WL version should be known, and registered as unknown, as only the symbols that exist
         when SetReplace loads are looked up. *)
      VerificationTest[
        Internal`WithLocalSettings[
          Null,
          With[{symbol = Symbol["System`PatternLengthBoundsTestSymbol"]},
            Block[{SetReplace`PackageScope`$unknownSystemSymbols = <|HoldComplete[symbol] -> True|>},
              PatternLengthBounds[#1[symbol]]]],
          Remove["System`PatternLengthBoundsTestSymbol"]],
        #2] & @@@ {
        {{#[x_]} &, {0, Infinity}},
        {{#, y_} &, {0, Infinity}},
        {{#[x_][y_], z_} &, {0, Infinity}},
        {HoldPattern[{f[#], y_}] &, {0, Infinity}},
        {HoldPattern[{x_[#], y_}] &, {0, Infinity}},
        {HoldPattern[{x_ /; #[x], y_}] &, {0, Infinity}},
        {HoldPattern[{x_, y_} /; #] &, {0, Infinity}},
        {{<|# -> 1|>, y_} &, {0, Infinity}},
        {{<|"a" -> #|>, y_} &, {0, Infinity}}},

      (* Looking up the symbols of a pattern doesn't evaluate them or run code that a user attaches to Context or
         SymbolName with upvalues. *)
      VerificationTest[
        Block[{evaluationCount = 0, symbol},
          symbol /: HoldPattern[Context[symbol]] := (++evaluationCount; "System`");
          symbol /: HoldPattern[SymbolName[symbol]] := (++evaluationCount; "PatternLengthBoundsTestSymbol");
          symbol := (++evaluationCount; Null);
          {PatternLengthBounds[HoldPattern[{symbol[x_], symbol, symbol[x_][y_]}]], evaluationCount}],
        {{3, 3}, 0}],

      (* Fails on WL versions with System` symbols that aren't known, and names them. Add them with
         scripts/updateKnownSystemSymbols.wls, and check them with the "PatternLengthBounds Pattern Constructs" tests.
         Local variables (with the attribute Temporary) and symbols without attributes, values, options, messages or
         syntax information are left out: built-in symbols, decorative ones such as CirclePlus among them, have some of
         these, and the System` symbols that WL creates later, which a fresh kernel doesn't have (a WL weed), usually
         don't, as NearestFailure from WolframAlphaClient and the local variable \[FormalX]$ from RulePlot's tests on
         15.0.1. SingularValues, which Interpreter creates with syntax information, is in the list. The names are
         printed in ASCII, as many System` names are private-use characters that don't show in a terminal. Names runs
         with only System` on the context path, as it gives the full name of a System` symbol that another context
         shadows. *)
      VerificationTest[
        ToString[#, InputForm, CharacterEncoding -> "PrintableASCII"] & /@ Select[
          Complement[
            Block[{$ContextPath = {"System`"}}, Names["System`*"]], Keys[SetReplace`PackageScope`$knownSystemSymbols]],
          ToExpression["System`" <> #, InputForm, definedSymbolQ] &],
        {}]
    }
  |>,
  "PatternLengthBounds Pattern Constructs" -> <|
    "init" -> (
      (* Compare the computed bounds with the pattern matcher for every System` symbol s, in {s[args]} and
         {s[_], s[args]}. A violation shows the pattern, the list lengths the matcher matched and the bounds computed
         for it. Symbols that aren't known (see scripts/updateKnownSystemSymbols.wls) get {0, Infinity} unless they are
         handled as pattern constructs, so this only checks them once they are known. *)
      trueQ[___] := True;
      $patternArgumentForms = {
        Hold[], Hold[_], Hold[__], Hold[___], Hold[x__], Hold[x___], Hold[_.], Hold[x_.], Hold[_Integer],
        Hold[__Integer], Hold[1], Hold[2], Hold[0], Hold["s"], Hold[{}], Hold[{_}], Hold[{__}], Hold[x], Hold[_ -> _],
        Hold[trueQ], Hold[True], Hold[Infinity], Hold[PatternSequence[_, _]], Hold[_, 2], Hold[_, 0], Hold[_, Infinity],
        Hold[_, {0, 2}], Hold[_, {2}], Hold[_, {0}], Hold[_, {1, 3}], Hold[__, 2], Hold[__, {0, 2}], Hold[___, {2}],
        Hold[___, {Infinity}], Hold[___, {Infinity, Infinity}], Hold[_, {Infinity}],
        Hold[x__, 2], Hold[_, _], Hold[__, __], Hold[_, __], Hold[__, _], Hold[_, ___], Hold[___, _], Hold[x_, x_],
        Hold[_, 1], Hold[__, 1], Hold[1, _], Hold[1, __], Hold[__, "s"], Hold["s", __], Hold[x, __], Hold[__, x],
        Hold[__, trueQ], Hold[trueQ, __], Hold[_, trueQ], Hold[x__, True], Hold[_, True, True], Hold[__, True, True],
        Hold[{_}, {__}], Hold[__, {}],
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
          lengths = matchedListLengths[pattern], bounds = PatternLengthBounds[pattern]},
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
      (* One test per System` symbol, so that a failure names the construct. *)
      With[{name = #}, VerificationTest[symbolPatternBoundsViolations[name], {}]] & /@
        (* Names runs with only System` on the context path, as it gives the full name of a System` symbol that another
           context shadows. *)
        Select[
          Block[{$ContextPath = {"System`"}}, Names["System`*"]],
          MatchQ[ToExpression["System`" <> #, InputForm, Hold], Hold[_Symbol]] &]
    }
  |>
|>
