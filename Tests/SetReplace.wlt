<|
  "SetReplace" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = Attributes[Global`testSymbolLeak] = {HoldAll};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
      Global`testSymbolLeak[args___] := SetReplace`PackageScope`testSymbolLeak[VerificationTest, args];
    ),
    "tests" -> {
      (* Symbol Leak *)

      testSymbolLeak[
        SetReplace[Range[10], {a_, b_} :> {a + b, a - b, a b}, 1000]
      ],

      (* Argument checks *)

      (** Argument count **)

      testUnevaluated[
        SetReplace[],
        {SetReplace::argt}
      ],

      testUnevaluated[
        SetReplace[Method -> "LowLevel"],
        {SetReplace::argt}
      ],

      (** Set is a list **)

      testUnevaluated[
        SetReplace[1, 1 -> 2],
        {SetReplace::setNotList}
      ],

      testUnevaluated[
        SetReplace[1, 1 -> 2, Method -> "LowLevel"],
        {SetReplace::setNotList}
      ],

      (** Rules are valid **)

      testUnevaluated[
        SetReplace[{1}, 1],
        {SetReplace::invalidRules}
      ],

      testUnevaluated[
        SetReplace[{1}, 1, Method -> "LowLevel"],
        {SetReplace::invalidRules}
      ],

      testUnevaluated[
        SetReplace[{1}, {1}],
        {SetReplace::invalidRules}
      ],

      (** Step count is valid **)

      testUnevaluated[
        SetReplace[{1}, {1 -> 2}, -1],
        {SetReplace::nonIntegerIterations}
      ],

      testUnevaluated[
        SetReplace[{1}, {1 -> 2}, -1, Method -> "LowLevel"],
        {SetReplace::nonIntegerIterations}
      ],

      testUnevaluated[
        SetReplace[{1}, {1 -> 2}, 1.5],
        {SetReplace::nonIntegerIterations}
      ],

      (** Options are valid **)

      testUnevaluated[
        SetReplace[{{0}}, {{0}} -> {{1}}, # -> 123],
        {SetReplace::optx}
      ] & /@ {"$$$InvalidOption###", "EventSelectionFunction"},

      (** Method is valid **)

      testUnevaluated[
        SetReplace[{{0}}, {{0}} -> {{1}}, Method -> "$$$InvalidMethod###"],
        {SetReplace::invalidMethod}
      ],

      (** TimeConstraint is valid **)

      With[{rule = ToPatternRules[{{1, 2}} -> {{1, 3}, {3, 2}}]}, testUnevaluated[
        SetReplace[{{0, 0}}, rule, 100, TimeConstraint -> #],
        {SetReplace::timc}
      ] & /@ {0, -1, "x"}],

      (* Implementation *)

      (** Simple examples **)

      VerificationTest[
        SetReplace[{}, {} :> {}],
        {}
      ],

      VerificationTest[
        SetReplace[{1, 2, 3}, 2 -> 5],
        {1, 3, 5}
      ],

      VerificationTest[
        SetReplace[{1, 2, 3}, 2 :> 5],
        {1, 3, 5}
      ],

      VerificationTest[
        SetReplace[{1, 2, 3}, {2 :> 5, 3 :> 6}, 2],
        {1, 5, 6}
      ],

      VerificationTest[
        SetReplace[{1, 2, 3}, {2 -> 5, 3 :> 6}, 2],
        {1, 5, 6}
      ],

      VerificationTest[
        SetReplace[{1, 2, 3}, {2 -> 5, 3 :> 6}, 10],
        {1, 5, 6}
      ],

      VerificationTest[
        SetReplace[{1, 2, 3}, {3, 2} -> 5],
        {1, 5}
      ],

      VerificationTest[
        SetReplace[{1, 2, 3}, 4 -> 5],
        {1, 2, 3}
      ],

      VerificationTest[
        SetReplace[{{1}}, {{1}} :> {}],
        {}
      ],

      VerificationTest[
        SetReplace[{{1}}, {{1}} :> {}, Method -> "LowLevel"],
        {}
      ],

      VerificationTest[
        SetReplace[{{1}}, {{1}} :> {}, Method -> "Symbolic"],
        {}
      ],

      VerificationTest[
        SetReplace[{{1}}, {{1}} :> {}, Method -> Automatic],
        {}
      ],

      VerificationTest[
        SetReplace[{{1}, {2}}, {{1}, {2}} :> {{3}}],
        {{3}}
      ],

      VerificationTest[
        SetReplace[{{2}, {1}}, {{1}, {2}} :> {{3}}],
        {{3}}
      ],

      VerificationTest[
        Module[{extraEdge},
           extraEdge =
             SetReplace[{{0, 1}}, {{a_, b_}} :> Module[{$0}, {{a, $0}, {$0, b}}]];
           SetReplace[extraEdge, {{a_, b_}, {b_, c_}} :> {{a, c}}]
         ],
        {{0, 1}}
      ],

      VerificationTest[
        SetReplace[{0}, 0 :> Module[{v}, v]],
        {Unique[]},
        SameTest -> (Dimensions[#1] == Dimensions[#2] &)
      ],

      VerificationTest[
        SetReplace[{{2, 2}, 1}, ToPatternRules[{{{3, 3}, 1} -> {3, 1, 3}}]],
        {2, 1, 2}
      ],

      VerificationTest[
        SetReplace[{{{2, 2}, 1}}, ToPatternRules[{{{3, 3}, 1} -> {3, 1, 3}}]],
        {{{2, 2}, 1}}
      ],

      (*** infinite number of steps is supported ***)
      VerificationTest[
        SetReplace[{{1, 2}, {2, 3}}, {{a_, b_}, {b_, c_}} :> {{a, c}}, Infinity, Method -> "LowLevel"],
        {{1, 3}}
      ],

      (*** global values of pattern names are ignored ***)
      (* Held, as a call left unevaluated would run again, without the value of a, once Block returns. *)
      VerificationTest[
        Block[{a = {1, 2}},
          With[{result = SetReplace[{{1, 2}}, {{a_, b_}} :> {{b, a}}, Method -> "LowLevel"]}, Hold[result]]],
        Hold[{{2, 1}}]
      ],

      VerificationTest[
        Block[{a = 1, b = 1}, SetReplace[{{1}, {2}}, {{a_}, {b_}} :> {{a, b}}]],
        {{1, 2}}
      ],

      (** Right-hand sides are evaluated after the match, as with Replace **)

      VerificationTest[
        SetReplace[{{1}}, {{x_}} :> {{ToString[x]}}],
        {{"1"}}
      ],

      VerificationTest[
        Block[{x = 5}, SetReplace[{{1}}, {{x_}} :> {{x + 1}}]],
        {{2}}
      ],

      (*** a symbol with a delayed value gets a new value in each event ***)
      VerificationTest[
        Block[{n = 0, r},
          r := ++n;
          MatchQ[SetReplaceList[{{0, 0}}, {{a_, b_}} :> {{b, r}}, 3], {{{0, 0}}, {{0, p_}}, {{p_, q_}}, {{q_, s_}}} /;
            Unequal[0, p, q, s]]],
        True
      ],

      (*** even if the value cannot be read ***)
      VerificationTest[
        Module[{n = 0, r},
          r := ++n;
          SetAttributes[r, {ReadProtected, Locked}];
          SetReplaceList[{{0, 0}}, {{a_, b_}} :> {{b, r}}, 3]],
        {{{0, 0}}, {{0, p_}}, {{p_, q_}}, {{q_, s_}}} /; Unequal[0, p, q, s],
        SameTest -> MatchQ
      ],

      (*** up values can change expressions with a symbol that has no own value ***)
      VerificationTest[
        Module[{n = 0, c},
          NumericQ[c] = True;
          c /: c + 1 := ++n;
          SetReplaceList[{{0, 0}}, {{a_, b_}} :> {{b, c + 1}}, 3]],
        {{{0, 0}}, {{0, p_}}, {{p_, q_}}, {{q_, s_}}} /; Unequal[0, p, q, s],
        SameTest -> MatchQ
      ],

      (*** and so can numerical values ***)
      VerificationTest[
        Module[{n = 0, c},
          NumericQ[c] = True;
          N[c, ___] := N[++n];
          SetReplaceList[{{0, 0}}, {{a_, b_}} :> {{b, c + 1.}}, 3]],
        {{{0, 0}}, {{0, p_}}, {{p_, q_}}, {{q_, s_}}} /; Unequal[0, p, q, s],
        SameTest -> MatchQ
      ],

      (*** functions other than built-in ones can have the NumericFunction attribute and change ***)
      VerificationTest[
        Module[{n = 0, f},
          SetAttributes[f, NumericFunction];
          f[_] := ++n;
          SetReplaceList[{{0, 0}}, {{a_, b_}} :> {{b, f[1]}}, 3]],
        {{{0, 0}}, {{0, p_}}, {{p_, q_}}, {{q_, s_}}} /; Unequal[0, p, q, s],
        SameTest -> MatchQ
      ],

      (*** and so can System` functions and constants without a built-in meaning ***)
      VerificationTest[
        Block[{CirclePlus, n = 0},
          SetAttributes[CirclePlus, NumericFunction];
          CirclePlus[_, _] := ++n;
          Protect[CirclePlus];
          SetReplaceList[{{0, 0}}, {{a_, b_}} :> {{b, CirclePlus[1, 2]}}, 3]],
        {{{0, 0}}, {{0, p_}}, {{p_, q_}}, {{q_, s_}}} /; Unequal[0, p, q, s],
        SameTest -> MatchQ
      ],

      VerificationTest[
        Block[{Diamond, n = 0},
          Diamond := ++n;
          SetAttributes[Diamond, Constant];
          Protect[Diamond];
          SetReplaceList[{{0, 0}}, {{a_, b_}} :> {{b, Diamond}}, 3]],
        {{{0, 0}}, {{0, p_}}, {{p_, q_}}, {{q_, s_}}} /; Unequal[0, p, q, s],
        SameTest -> MatchQ
      ],

      (*** symbols with constant own values are the vertices of their values ***)
      VerificationTest[
        Block[{x = 0, y, z}, y := 1/2; z := x;
          SetReplace[{{1}}, {{{1}} :> {{x, y, z}}, {{0, 1/2, 0}} :> {{2}}}, 2, Method -> "LowLevel"]],
        {{2}}
      ],

      (*** and so are numeric expressions of them ***)
      VerificationTest[
        Block[{k = 5},
          With[{result = SetReplace[{{1, 2}}, {{a_, b_}} :> {{b, k + 1}}, Method -> "LowLevel"]}, Hold[result]]],
        Hold[{{2, 6}}]
      ],

      (*** symbols that functions return on failure are constants ***)
      VerificationTest[
        SetReplace[{{1}}, {{1}} :> {{$Failed}}, Method -> "LowLevel"],
        {{$Failed}}
      ],

      (*** Nothing is not a vertex, as lists drop it ***)
      VerificationTest[
        SetReplace[{{1}}, {{{1}} :> {{Nothing}}, {{a_}} :> {{2}}}, 2],
        {{}}
      ],

      (*** built-in constants are the vertices of their values ***)
      VerificationTest[
        SetReplace[{{1}}, {{{1}} :> {{I}}, {{I}} :> {{2}}}, 2, Method -> "LowLevel"],
        {{2}}
      ],

      (*** numeric expressions are constants, the vertices of their values ***)
      VerificationTest[
        SetReplace[{{1, Pi/2}}, {{{1, a_}} :> {{a, Pi/2, 2^10}}, {{a_, a_, 1024}} :> {{2}}}, 2, Method -> "LowLevel"],
        {{2}}
      ],

      VerificationTest[
        SetReplace[{{1}}, {{{1}} :> {{1 + I}}, {{1 + I}} :> {{2}}}, 2, Method -> "LowLevel"],
        {{2}}
      ],

      (*** pattern names and Module variables with global values are not constants ***)
      VerificationTest[
        Block[{x = 0, y = {0}},
          MatchQ[SetReplace[{{1}}, {{x_}} :> Module[{y}, {{x, y}}], Method -> "LowLevel"], {{1, _Symbol}}]],
        True
      ],

      VerificationTest[
        Length @ SetReplace[{{1}}, {{{1}} :> {{Unique[], Unique[]}}, {{a_, a_}} :> {}}, 2],
        1
      ],

      VerificationTest[
        Block[{y}, {SetReplace[{{1}}, {{x_}} :> Module[{y = x + 1}, {{x, y}}]], ValueQ[y]}],
        {{{1, 2}}, False}
      ],

      (*** expressions with pattern names or Module variables, even as heads, are not constants ***)
      VerificationTest[
        SetReplace[{{1}}, {{E_}} :> {{E + 1}}],
        {{2}}
      ],

      VerificationTest[
        MatchQ[SetReplace[{{1}}, {{a_}} :> Module[{E}, {{a, E + 1}}]], {{1, 1 + Except[E, _Symbol]}}],
        True
      ],

      VerificationTest[
        SetReplace[{{Cos}}, {{Sin_}} :> {{Sin[1]}}],
        {{Cos[1]}}
      ],

      (*** a Module variable named like a pattern makes a new vertex, as with Replace ***)
      VerificationTest[
        Block[{z}, MatchQ[SetReplace[{{z}}, {{x_}} :> Module[{x}, {{x}}]], {{Except[z, _Symbol]}}]],
        True
      ],

      (*** HoldComplete, which wraps output elements during the method choice, can be a pattern name ***)
      VerificationTest[
        SetReplace[{{1}}, {{HoldComplete_}} :> {{1/2}}, Method -> "LowLevel"],
        {{1/2}}
      ],

      (*** choosing the method evaluates no part of the rule, not even Evaluate[...] ***)
      VerificationTest[
        SetReplace[{{1}}, {{x_}} :> {{Evaluate[ToString[x]]}}],
        {{"1"}}
      ],

      VerificationTest[
        Block[{n = 0}, Quiet[SetReplace[{{1}}, #, Method -> "LowLevel"], SetReplace::lowLevelNotImplemented]; n],
        0
      ] & /@ {{{1}} :> {{Evaluate[n++; {2}]}}, {{1}} :> {{Evaluate[n++] + 1}}},

      VerificationTest[
        Block[{n = 0, y}, y := (n++; 1); {SetReplace[{{1}}, {{Unevaluated[y]}} :> {{2}}], n}],
        {{{1}}, 0}
      ],

      VerificationTest[
        Module[{n = 0, c},
          UpValues[c] = {HoldPattern[NumericQ[c]] :> (n++; True)};
          Quiet[SetReplace[{{1}}, {{1}} :> {{c + 1}}, Method -> "LowLevel"], SetReplace::lowLevelNotImplemented];
          n],
        0
      ],

      (*** vertices are held completely, so up values of Hold don't change them ***)
      VerificationTest[
        Module[{g}, g /: Hold[g] := 0; SetReplace[{{g}}, {{x_}} :> {{x, x}}, Method -> "LowLevel"] === {{g, g}}],
        True
      ],

      (*** atoms are constants, as matched values are not substituted into them, as with Replace ***)
      VerificationTest[
        SetReplace[{{1}}, {{x_}} -> {{<|"a" -> x|>}}, Method -> "LowLevel"],
        Replace[{{1}}, {{x_}} -> {{<|"a" -> x|>}}]
      ],

      (** Examples not supported by LowLevel implementation **)

      (*** not a hypergraph ***)
      testUnevaluated[
        SetReplace[{1}, {1 -> 2}, Method -> "LowLevel"],
        {SetReplace::lowLevelNotImplemented}
      ],

      (*** rule is not local ***)
      testUnevaluated[
        SetReplace[{{1, 2}, {3, 4}}, {{1, 2}, {3, 4}} -> {{1, 3}, {2, 4}}, Method -> "LowLevel"],
        {SetReplace::lowLevelNotImplemented}
      ],

      (*** nothing -> something ***)
      testUnevaluated[
        SetReplace[{{1, 2}, {3, 4}}, {} -> {{1, 3}, {2, 4}}, Method -> "LowLevel"],
        {SetReplace::lowLevelNotImplemented}
      ],

      (*** Module variables that are not symbols ***)
      testUnevaluated[
        SetReplace[{{1}}, {{x_}} :> Module[{1}, {{x, 1}}], Method -> "LowLevel"],
        {SetReplace::lowLevelNotImplemented}
      ],

      (*** right-hand side elements that are neither atoms nor numeric before evaluation ***)
      testUnevaluated[
        SetReplace[{{1}}, {{x_}} :> {{ToString[x]}}, Method -> "LowLevel"],
        {SetReplace::lowLevelNotImplemented}
      ],

      testUnevaluated[
        SetReplace[{{1}}, #, Method -> "LowLevel"],
        {SetReplace::lowLevelNotImplemented}
      ] & /@ {{{x_}} :> {{x, RandomReal[]}}, {{x_}} :> {{x, RandomInteger[10]}}, {{x_}} :> {{x, Hash[1]}}},

      (*** kernel variables, which change as the kernel runs ***)
      VerificationTest[
        Head[SetReplace[{{1}}, {{x_}} :> {{x, $ModuleNumber}}, Method -> "LowLevel"]],
        SetReplace,
        {SetReplace::lowLevelNotImplemented}
      ],

      (*** chains of symbols with constant values, which the check follows once ***)
      VerificationTest[
        Module[{chain = Table[Unique["x", Temporary], 30]},
          With[{first = First[chain], last = Last[chain]},
            Do[With[{symbol = chain[[i]], next = chain[[i + 1]]}, symbol := next + 1], {i, 29}];
            last = 0;
            TimeConstrained[SetReplace[{{1}}, {{1}} :> {{first}}, Method -> "LowLevel"], 10]]],
        {{29}}
      ],

      (*** symbols with conditional own values ***)
      VerificationTest[
        Module[{n = 0, c}, c /; EvenQ[++n] := 0; Head[SetReplace[{{1}}, {{x_}} :> {{x, c}}, Method -> "LowLevel"]]],
        SetReplace,
        {SetReplace::lowLevelNotImplemented}
      ],

      (*** symbols with values defined in terms of themselves ***)
      VerificationTest[
        Module[{y}, y := 1 + y; Head[SetReplace[{{1}}, {{x_}} :> {{x, y}}, Method -> "LowLevel"]]],
        SetReplace,
        {SetReplace::lowLevelNotImplemented}
      ],

      (*** numeric expressions with symbols whose values are not numbers, even if NumericQ says they are ***)
      VerificationTest[
        Module[{n = 0, c}, NumericQ[c] = True; c = <|"a" :> ++n|>;
          Head[SetReplace[{{1}}, {{x_}} :> {{x, Max[c]}}, Method -> "LowLevel"]]],
        SetReplace,
        {SetReplace::lowLevelNotImplemented}
      ],

      (*** numeric expressions with symbols whose values can change ***)
      VerificationTest[
        Module[{c}, NumericQ[c] = True; c := RandomReal[];
          Head[SetReplace[{{1}}, {{x_}} :> {{x, c + 1}}, Method -> "LowLevel"]]],
        SetReplace,
        {SetReplace::lowLevelNotImplemented}
      ],

      (* TimeConstraint *)

      VerificationTest[
        SetReplace[{{0, 0}}, ToPatternRules[{{1, 2}} -> {{1, 3}, {3, 2}}], 100000, Method -> #, TimeConstraint -> 0.1],
        $Aborted
      ] & /@ $SetReplaceMethods,

      VerificationTest[
        TimeConstrained[SetReplace[{{0, 0}}, ToPatternRules[{{1, 2}} -> {{1, 3}, {3, 2}}], 100000, Method -> #], 0.1],
        $Aborted
      ] & /@ $SetReplaceMethods
    }
  |>
|>
