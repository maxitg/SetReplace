Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["compileLeftHandSides"]
PackageScope["ruleInputs"]
PackageScope["tokenPatternMatches"]
PackageScope["heldValue"]
PackageScope["heldAtomQ"]

(* Left-hand sides of rules match lists of tokens. To find candidates for them quickly, we split them into patterns for
   single tokens, which libSetReplace then joins by the values of their variables.

   These patterns only have to match everything that the left-hand side can match, as the rule itself is evaluated for
   each candidate before it becomes an event. So, everything that is not recognized here is replaced with a pattern that
   matches any token. This makes the search slower, but does not change its result. *)

(* The result is {patterns, compiledLeftHandSides}. Each pattern is {heldPattern, {heldVariable, ...}}, and each
   compiled left-hand side is {{minLength, maxLength}, elements}, where an element is
   {minLength, maxLength, {patternIndex, variableIndex, ...}}. Indices start from 0 as in libSetReplace.
   The argument is a list of HoldComplete[leftHandSide]. *)

compileLeftHandSides[leftHandSides_] := ModuleScope[
  parsed = parseLeftHandSide /@ leftHandSides;
  elements = parsed[[All, 2]];
  (* Only patterns that certainly match the same tokens can have the same key. *)
  patternKeys = MapIndexed[If[hasExactIdentityQ[#1], #1, {#1, #2}] &, elements[[All, All, 3]], {2}];
  patternsByKey = AssociationThread[Catenate[patternKeys] -> Catenate[elements[[All, All, 3]]]];
  patternIndices = AssociationThread[Keys[patternsByKey] -> Range[Length[patternsByKey]] - 1];
  {Values[patternsByKey],
   Transpose[{parsed[[All, 1]], MapThread[encodeElements, {elements, Map[patternIndices, patternKeys, {2}]}]}]}
];

encodeElements[elements_, patternIndices_] := ModuleScope[
  variables = DeleteDuplicates @ Catenate[elements[[All, 3, 2]]];
  variableIndices = AssociationThread[variables -> Range[Length[variables]] - 1];
  MapThread[{#1[[1]], #1[[2]], Prepend[variableIndices /@ #1[[3, 2]], #2]} &, {elements, patternIndices}]
];

$anyToken = {HoldComplete[_], {}};

parseLeftHandSide[leftHandSide : HoldComplete[pattern_]] := {
  PatternLengthBounds[HoldPattern[pattern]],
  Replace[listElements[leftHandSide], $Failed -> {{0, Infinity, $anyToken}}]};

(* Elements of a pattern that is written as a list. *)
listElements[HoldComplete[Verbatim[Condition][pattern_, __]]] := listElements[HoldComplete[pattern]];
listElements[HoldComplete[Verbatim[PatternTest][pattern_, _]]] := listElements[HoldComplete[pattern]];
listElements[HoldComplete[Verbatim[HoldPattern][pattern_]]] := listElements[HoldComplete[pattern]];
listElements[HoldComplete[Verbatim[Pattern][_Symbol, pattern_]]] := listElements[HoldComplete[pattern]];
listElements[HoldComplete[{elements___}]] := parseElement /@ List @@ Map[HoldComplete, HoldComplete[elements]];
listElements[_] := $Failed;

(* Variables of sequences are not used, because they have more than one token. *)
parseElement[HoldComplete[Verbatim[Pattern][_Symbol, pattern : _BlankSequence | _BlankNullSequence]]] :=
  parseElement[HoldComplete[pattern]];
parseElement[HoldComplete[Verbatim[BlankSequence][head___]]] := {1, Infinity, {HoldComplete[Blank[head]], {}}};
parseElement[HoldComplete[Verbatim[BlankNullSequence][head___]]] := {0, Infinity, {HoldComplete[Blank[head]], {}}};
parseElement[element : HoldComplete[pattern_]] := Append[
  PatternLengthBounds[HoldPattern[{pattern}]],
  singleTokenPattern @ Replace[
    element,
    (* All repetitions have the same values of variables. *)
    HoldComplete[Verbatim[Repeated][repeated_] | Verbatim[RepeatedNull][repeated_]] :> HoldComplete[repeated]]];

singleTokenPattern[HoldComplete[pattern_]] /; PatternLengthBounds[HoldPattern[{pattern}]] =!= {1, 1} := $anyToken;
singleTokenPattern[pattern_] := With[{patternWithoutTests = removeTests[pattern]},
  {patternWithoutTests,
   DeleteDuplicates @
     Cases[patternWithoutTests, Verbatim[Pattern][variable_Symbol, _] :> HoldComplete[variable], All, Heads -> True]}
];

(* A test can be random or have side effects, so it is only used here if it is known that evaluating it again in the
   rule does not change anything. Without the other tests, a pattern matches everything that it matches with them,
   except in the following cases, in which it could match less. *)

removeTests[pattern_] := First[$anyToken] /; Or[
  (* Default values are not parts of tokens, so they can have side effects in tests even if inertTokenQ is True. *)
  !FreeQ[pattern, Verbatim[Optional][__]] && !FreeQ[pattern, $test],
  (* Except[a_] can also depend on the value of a_ from other tokens. *)
  !FreeQ[pattern, Verbatim[Except][excluded_, ___] /; !FreeQ[HoldComplete[excluded], $variableOrUnknownTest]],
  (* These are parts of the expression to match, rather than variables or tests. *)
  !FreeQ[pattern, Verbatim[Verbatim][literal_] /; !FreeQ[HoldComplete[literal], $variableOrUnknownTest]],
  (* FreeQ and ReplaceAll don't look at keys. *)
  !FreeQ[pattern, association_Association /; And[
    AssociationQ[Unevaluated[association]],
    !FreeQ[Keys[association], Verbatim[Pattern][__] | $test | _Association]]]];
removeTests[pattern_] := pattern //. {
  Verbatim[PatternTest][tested_, test_] /; !repeatableTestQ[test] :> tested,
  Verbatim[Condition][tested_, condition__] /; !repeatableConditionQ[tested, condition] :> tested};

$test = Verbatim[PatternTest][__] | Verbatim[Condition][__];

$variableOrUnknownTest = Alternatives[
  Verbatim[Pattern][__],
  Verbatim[PatternTest][_, test_] /; !repeatableTestQ[test],
  Verbatim[Condition][tested_, condition__] /; !repeatableConditionQ[tested, condition]];

(* A condition can also use variables from outside of its pattern, which might be in other tokens. *)
Attributes[repeatableConditionQ] = {HoldAllComplete};
repeatableConditionQ[pattern_, test__] := With[{
    variables = Alternatives @@ Cases[
      HoldComplete[pattern], Verbatim[Pattern][variable_Symbol, _] :> HoldPattern[variable], All, Heads -> True]},
  onlyContainsQ[$repeatableFunctions | variables][HoldComplete[test]]
];

Attributes[repeatableTestQ] = {HoldAllComplete};
repeatableTestQ[test_] := onlyContainsQ[$repeatableFunctions][HoldComplete[test]];

(* These don't have side effects for tokens that satisfy inertTokenQ. *)
$repeatableFunctions = Alternatives[
  Function, Slot, List, True, False, And, Or, Not, Xor,
  Equal, Unequal, SameQ, UnsameQ, Less, LessEqual, Greater, GreaterEqual, Inequality,
  Positive, Negative, NonPositive, NonNegative,
  Plus, Times, Power, Subtract, Divide, Minus, Mod, Quotient, Abs, Sign, Min, Max, Total,
  Length, First, Last, Part, Head, Integer, Rational, Real, String,
  EvenQ, OddQ, PrimeQ, Divisible, IntegerQ, NumberQ, NumericQ, ExactNumberQ, InexactNumberQ,
  StringQ, AtomQ, ListQ, VectorQ, MatrixQ, MemberQ, OrderedQ, DuplicateFreeQ];

(* Whether no part of a token can evaluate to something else. Otherwise, a test can, for example, evaluate ++n in
   Hold[++n], or call a token that is a function. *)
inertTokenQ[token_] := onlyContainsQ[List | True | False | _Symbol ? inertSymbolQ][HoldComplete[token]];

(* Built-in functions are protected, and don't have values. *)
Attributes[inertSymbolQ] = {HoldAllComplete};
inertSymbolQ[symbol_] :=
  FreeQ[Attributes[symbol], Protected | ReadProtected] &&
    Catenate[{OwnValues[symbol], DownValues[symbol], SubValues[symbol], UpValues[symbol]}] === {};

onlyContainsQ[symbols_][expr_HoldComplete] := FreeQ[
  expr, Except[_Integer | _Rational | _Real | _Complex | _String | HoldComplete | symbols, _ ? heldAtomQ]];

Attributes[heldAtomQ] = {HoldAllComplete};
heldAtomQ[expr_] := AtomQ[Unevaluated[expr]];

(* All possible inputs of a rule for a given number of tokens. There can be more than one, for example, {a_, b_, b_} and
   {a_, a_, b_} for {a_ .., b_ ..}. *)
ruleInputs[{{minLength_, maxLength_}, _}, length_] := {} /; !(minLength <= length <= maxLength);
ruleInputs[{_, elements_}, length_] := ModuleScope[
  {minLengthsBefore, maxLengthsBefore} = Most[FoldList[Plus, 0, elements[[All, #]]]] & /@ {1, 2};
  Lookup[
    Fold[
      prependElement,
      <|0 -> {{}}|>,
      Reverse @ Transpose[{elements, length - maxLengthsBefore, length - minLengthsBefore}]],
    length,
    {}]
];

(* Keys of inputs are numbers of tokens, and values are lists of all distinct inputs for them. There can be many ways to
   split tokens between elements that give the same inputs, so duplicates are deleted for each element. *)
prependElement[inputs_, {{minLength_, maxLength_, input_}, minTotalLength_, maxTotalLength_}] := Association @ Table[
  totalLength -> DeleteDuplicates @ Catenate @ Table[
    Join[ConstantArray[input, length], #] & /@ Lookup[inputs, totalLength - length, {}],
    {length, minLength, Min[maxLength, totalLength]}],
  {totalLength, Max[minTotalLength, 0], maxTotalLength}];

(* Yields {number of variables, function}. The function gives values of variables for all ways to match a token as a
   list of {heldValue[value], ...}. It is heldValue[] if the match does not restrict the variable, which happens, for
   example, if it is only in some of the Alternatives. *)

tokenPatternMatches[{HoldComplete[pattern_], variables_}] := {
  Length[variables],
  matchToken[
    RuleDelayed @@ Append[HoldComplete[HoldPattern[{pattern}]], heldValues @@ heldValue @@@ variables],
    Length[variables],
    !FreeQ[HoldComplete[pattern], $test]]};

(* These are used instead of List and HoldComplete because variables can have any names, including these. *)
Attributes[heldValues] = Attributes[heldValue] = {HoldAllComplete};

(* This is not a pure function, because both patterns and tokens can contain Slot. *)
matchToken[_, variableCount_, True][token_] /; !inertTokenQ[token] := {ConstantArray[heldValue[], variableCount]};
matchToken[rule_, variableCount_, _][token_] := tryMatching[
  ConstantArray[heldValue[], variableCount],
  List @@@ ReplaceList[{token}, rule, If[variableCount === 0, 1, Infinity]]];

(* If there are messages, for example, because the pattern is invalid, we can't tell if the token matches, so it is
   always a candidate. Then, the rule shows the same messages if it gets the same token. *)
Attributes[tryMatching] = {HoldRest};
tryMatching[noValues_, matches_] := Quiet @ Check[matches, {noValues}];
