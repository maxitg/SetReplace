Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["compileLeftHandSides"]
PackageScope["ruleInputs"]
PackageScope["tokenPatternMatches"]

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
  patterns = DeleteDuplicates @ Catenate[parsed[[All, 2, All, 3]]];
  patternIndices = AssociationThread[patterns -> Range[Length[patterns]] - 1];
  {patterns, MapAt[encodeElements[patternIndices], 2] /@ parsed}
];

encodeElements[patternIndices_][elements_] := ModuleScope[
  variables = DeleteDuplicates @ Catenate[elements[[All, 3, 2]]];
  variableIndices = AssociationThread[variables -> Range[Length[variables]] - 1];
  {#1, #2, Prepend[variableIndices /@ Last[#3], patternIndices[#3]]} & @@@ elements
];

$anyToken = {HoldComplete[_], {}};

parseLeftHandSide[leftHandSide : HoldComplete[pattern_]] := With[{lengthBounds = PatternLengthBounds[pattern]},
  {lengthBounds, Replace[listElements[leftHandSide], $Failed -> {{0, Infinity, $anyToken}}]}
];

(* Elements of a pattern that is written as a list. *)
listElements[HoldComplete[Verbatim[Condition][pattern_, __]]] := listElements[HoldComplete[pattern]];
listElements[HoldComplete[Verbatim[HoldPattern][pattern_]]] := listElements[HoldComplete[pattern]];
listElements[HoldComplete[Verbatim[Pattern][_Symbol, pattern_]]] := listElements[HoldComplete[pattern]];
listElements[HoldComplete[{elements___}]] := parseElement /@ List @@ Map[HoldComplete, HoldComplete[elements]];
listElements[_] := $Failed;

(* Variables of sequences are not used, because they have more than one token. *)
parseElement[HoldComplete[Verbatim[Pattern][_Symbol, pattern : _BlankSequence | _BlankNullSequence]]] :=
  parseElement[HoldComplete[pattern]];
parseElement[HoldComplete[Verbatim[BlankSequence][head___]]] := {1, Infinity, {HoldComplete[Blank[head]], {}}};
parseElement[HoldComplete[Verbatim[BlankNullSequence][head___]]] := {0, Infinity, {HoldComplete[Blank[head]], {}}};
(* All repetitions have the same values of variables. *)
parseElement[HoldComplete[Verbatim[Repeated][pattern_]]] := parseRepeated[1, HoldComplete[pattern]];
parseElement[HoldComplete[Verbatim[RepeatedNull][pattern_]]] := parseRepeated[0, HoldComplete[pattern]];
parseElement[element : HoldComplete[pattern_]] := With[{lengthBounds = PatternLengthBounds[HoldPattern[{pattern}]]},
  Append[lengthBounds, If[lengthBounds === {1, 1}, singleTokenPattern[element], $anyToken]]
];

parseRepeated[minLength_, HoldComplete[pattern_]] := {
  minLength,
  Infinity,
  If[PatternLengthBounds[HoldPattern[{pattern}]] === {1, 1}, singleTokenPattern[HoldComplete[pattern]], $anyToken]};

singleTokenPattern[pattern_] := If[FreeQ[pattern, Verbatim[Except][excluded_, ___] /; hasVariablesQ[excluded]],
  {pattern,
   DeleteDuplicates @
     Cases[pattern, Verbatim[Pattern][variable_Symbol, _] :> HoldComplete[variable], All, Heads -> True]}
,
  (* Except[a_] can depend on the value of a_ from other tokens. *)
  $anyToken
];

Attributes[hasVariablesQ] = {HoldAllComplete};
hasVariablesQ[pattern_] := !FreeQ[HoldComplete[pattern], Verbatim[Pattern][__]];

(* All possible inputs of a rule for a given number of tokens. There can be more than one, for example, {a_, b_, b_} and
   {a_, a_, b_} for {a_ .., b_ ..}. *)

ruleInputs[{{minLength_, maxLength_}, _}, length_] := {} /; !(minLength <= length <= maxLength);
ruleInputs[{_, elements_}, length_] :=
  DeleteDuplicates @ Map[
    Catenate @ MapThread[ConstantArray, {elements[[All, 3]], #}] &,
    elementLengths[elements[[All, {1, 2}]], length]];

elementLengths[{}, 0] := {{}};
elementLengths[{}, _] := {};
elementLengths[{{minLength_, maxLength_}, rest___}, length_] := Catenate @ Table[
  Prepend[firstLength] /@ elementLengths[{rest}, length - firstLength],
  {firstLength, minLength, Min[maxLength, length - Total[{rest}[[All, 1]]]]}];

(* Yields {number of variables, function}. The function gives values of variables for all ways to match a token as a list
   of {HoldComplete[value], ...}. The value is HoldComplete[] if the match does not restrict the variable, which happens,
   for example, if it is only in some of the Alternatives. *)

tokenPatternMatches[{HoldComplete[pattern_], {}}] :=
  {0, tryMatching[{}, If[MatchQ[{#}, HoldPattern[{pattern}]], {{}}, {}] &]};

tokenPatternMatches[{HoldComplete[pattern_], variables_}] := With[{
    rule = RuleDelayed @@ Append[HoldComplete[HoldPattern[{pattern}]], variables]},
  {Length[variables],
   tryMatching[
     ConstantArray[HoldComplete[], Length[variables]],
     DeleteDuplicates[removeUnusedVariables[variables] /@ ReplaceList[{#}, rule]] &]}
];

(* Variables without values are sometimes left as they are. It is not a problem if that actually is the value. *)
removeUnusedVariables[variables_][values_] := MapThread[If[#1 === #2, HoldComplete[], #1] &, {values, variables}];

(* If there are messages, for example, from a condition, we can't tell if the token matches, so it is always a candidate.
   Then, the rule shows the same messages if it gets the same token. *)
tryMatching[noValues_, function_][token_] := Quiet @ Check[function[token], {noValues}];
