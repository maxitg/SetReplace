Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["evolveSetSubstitutionSystem"]
PackageScope["decodeEvolution"]
PackageScope["hasExactIdentityQ"]
PackageScope["toMachineLimit"]

(* This is the implementation of systems that replace sets of tokens. libSetReplace finds candidates for events based on
   how each token matches patterns for single tokens. The outputs are determined here by evaluating the rules.

   leftHandSides is a list of HoldComplete[pattern], where pattern should match everything that can be an input of a
   rule.
   instantiate[ruleIndex, {token, ...}] should yield a list of {outputToken, ...} for all ways to instantiate the rule.
   It is only called once for each candidate, and only if it is the next event unless its result is empty. *)

importLibSetReplaceFunction[
  "setSubstitutionSystemCreate" -> cpp$create,
  {Integer,                  (* system ID *)
   {Integer, 1, "Constant"}, (* number of variables in each pattern *)
   Integer,                  (* number of initial tokens *)
   {Integer, 1, "Constant"}, (* pattern matches of initial tokens *)
   {Integer, 1, "Constant"}, (* {max generation, max destroyer events, whether inputs should be spacelike} *)
   {Integer, 1, "Constant"}}, (* event order *)
  "Void"];

importLibSetReplaceFunction[
  "setSubstitutionSystemAddRule" -> cpp$addRule,
  {Integer,                   (* system ID *)
   Integer,                   (* rule ID *)
   {Integer, 1, "Constant"}}, (* {pattern, variables...} for each of the inputs *)
  "Void"];

importLibSetReplaceFunction[
  "setSubstitutionSystemNextMatch" -> cpp$nextMatch,
  {Integer},     (* system ID *)
  {Integer, 1}]; (* {} or {rule ID, whether the outputs can be inputs, inputs...} *)

importLibSetReplaceFunction[
  "setSubstitutionSystemAddEvent" -> cpp$addEvent,
  {Integer,                   (* system ID *)
   Integer,                   (* number of outputs *)
   {Integer, 1, "Constant"}}, (* pattern matches of outputs *)
  "Void"];

importLibSetReplaceFunction["setSubstitutionSystemDeleteMatch" -> cpp$deleteMatch, {Integer}, "Void"];

importLibSetReplaceFunction[
  "setSubstitutionSystemEvolution" -> cpp$evolution,
  {Integer},     (* system ID *)
  {Integer, 1}]; (* tokens and events *)

declareMessage[General::noLibSetReplace, "libSetReplace is required to evaluate `expr`, but it is not available."];
declareMessage[General::setSubstitutionFailed, "libSetReplace failed to evaluate `expr`."];

(* This is for instantiate functions of multiple systems. *)
declareMessage[General::ruleInstantiationMessage,
               "Messages encountered while instantiating the rule `rule` for inputs `inputs`."];

evolveSetSubstitutionSystem[leftHandSides_, instantiate_, init_, parameters_] := Block[{
    matchFunctions, encodedTokens = <||>, valueIndices = <||>},
  Module[{
      patterns, compiledLeftHandSides, variableCounts, nextInputCount, maxInputCount, maxMatchedInputCount, system,
      systemID, tokens, remainingOutputs = <||>, eventCount = 0, terminationReason, match, ruleIndex, inputs, outputs},
    If[!$libSetReplaceAvailable, throw[Failure["noLibSetReplace", <||>]]];
    {patterns, compiledLeftHandSides} = compileLeftHandSides[leftHandSides];
    {variableCounts, matchFunctions} = If[patterns === {}, {{}, {}}, Transpose[tokenPatternMatches /@ patterns]];
    nextInputCount = Ceiling @ Max[Lookup[parameters, MinEventInputs, 0], Min[compiledLeftHandSides[[All, 1, 1]]]];
    maxInputCount = Min[Lookup[parameters, MaxEventInputs, Infinity], Max[compiledLeftHandSides[[All, 1, 2]]]];
    (* If there are no matches with this or a larger number of inputs, there are no matches with more inputs either, as
       removing one of the tokens from a sequence would give a match. *)
    maxMatchedInputCount = Max[nextInputCount, DeleteCases[compiledLeftHandSides[[All, 1, 1]], Infinity]] - 1;

    tokens = CreateDataStructure["DynamicArray", init];
    system = CreateManagedLibraryExpression["SetReplaceSetSubstitutionSystem", setSubstitutionSystem];
    systemID = ManagedLibraryExpressionID[system, "SetReplaceSetSubstitutionSystem"];
    checkLibraryResult @ cpp$create[
      systemID,
      variableCounts,
      Length[init],
      encodeTokens[init],
      (* A single input is always spacelike, so there is no need to keep track of it. *)
      Append[toMachineLimit /@ Lookup[parameters, {MaxGeneration, MaxDestroyerEvents}], Boole[maxInputCount > 1]],
      $eventOrder];

    terminationReason = Catch[
      While[True,
        If[eventCount >= Floor[parameters[MaxEvents]], Throw["MaxEvents", $$terminationReason]];
        (* Matches with fewer inputs go first, so rules for larger numbers of inputs are only added if there are no more
           matches with smaller ones. *)
        While[(match = checkLibraryResult @ cpp$nextMatch[systemID]) === {},
          If[nextInputCount > Min[maxInputCount, maxMatchedInputCount + 1, tokens["Length"]],
            Throw["Complete", $$terminationReason]
          ];
          MapIndexed[addRules[systemID, nextInputCount], compiledLeftHandSides];
          nextInputCount++;
        ];
        ruleIndex = First[match];
        inputs = match[[3 ;;]] + 1;
        maxMatchedInputCount = Max[maxMatchedInputCount, Length[inputs]];
        outputs = Lookup[
          remainingOutputs, Key[{ruleIndex, inputs}], instantiate[ruleIndex + 1, tokens["Part", #] & /@ inputs]];
        If[outputs =!= {},
          checkLibraryResult @ cpp$addEvent[
            systemID, Length[First[outputs]], If[match[[2]] === 1, encodeTokens[First[outputs]], {}]];
          tokens["Append", #] & /@ First[outputs];
          eventCount++;
        ];
        If[Length[outputs] <= 1,
          checkLibraryResult @ cpp$deleteMatch[systemID];
          KeyDropFrom[remainingOutputs, Key[{ruleIndex, inputs}]];
        ,
          remainingOutputs[{ruleIndex, inputs}] = Rest[outputs];
        ];
      ]
    ,
      $$terminationReason
    ];

    tokenEventMultihistory @ Join[
      <|"TerminationReason" -> terminationReason, "Tokens" -> Normal[tokens]|>,
      Last @ decodeEvolution @ checkLibraryResult @ cpp$evolution[systemID]]
  ]
];

addRules[systemID_, inputCount_][leftHandSide_, {ruleIndex_}] := Scan[
  checkLibraryResult[cpp$addRule[systemID, ruleIndex - 1, encodeNestedLists[#]]] &,
  ruleInputs[leftHandSide, inputCount]];

checkLibraryResult[result_List] := result;
checkLibraryResult[Null] := Null;
checkLibraryResult[_] := throw[Failure["setSubstitutionFailed", <||>]];

(* This is {"InputCount", "SortedInputTokenIndices", "InputTokenIndices", "RuleIndex"}. The codes are in
   libSetReplace/OrderingSpec.hpp. *)
$eventOrder = {5, 0, 0, 0, 2, 0, 3, 0};

(* Tokens are encoded as described in setSubstitutionSystemCreate in libSetReplace/WolframLanguageAPI.hpp. *)

encodeTokens[tokens_] := Catenate[encodeToken /@ tokens];

encodeToken[token_] /; hasExactIdentityQ[heldValue[token]] :=
  Lookup[encodedTokens, Key[token], encodedTokens[token] = matchAndEncodeToken[token]];
encodeToken[token_] := matchAndEncodeToken[token];

matchAndEncodeToken[token_] := Catenate[Function[match, encodeMatches[match[token]]] /@ matchFunctions];

encodeMatches[matches_] := With[{ways = DeleteDuplicates[Map[valueIndex, matches, {2}]]},
  Prepend[Catenate[ways], Length[ways]]
];

(* Values have the same index if the pattern matcher treats them as the same. If that can't be determined without
   comparing them to each other, they don't have an index, so they don't restrict candidates. *)
valueIndex[value_] := Lookup[
  valueIndices, value, valueIndices[value] = If[hasExactIdentityQ[value], Length[valueIndices], $anyValue]];

(* Same as anyValue in libSetReplace *)
$anyValue = -1;

(* Whether the pattern matcher treats an expression as the same as another one if and only if they are the same key of
   an Association. This is not the case for some nearly equal numbers. They match each other if they have arbitrary
   precision, or if they are in packed arrays and some of the other atomic objects such as NumericArray. However, packed
   arrays have the same keys as unpacked ones, in which nearly equal numbers don't match each other. *)
hasExactIdentityQ[heldValue[]] := False;
hasExactIdentityQ[heldValue[value_Real]] := MachineNumberQ[Unevaluated[value]];
hasExactIdentityQ[value_] :=
  FreeQ[value, _Real | _Complex | Except[_Symbol | _Integer | _Rational | _String, _ ? heldAtomQ]];

(* libSetReplace only takes machine integers. Larger limits cannot be reached. Fractional ones allow the same events as
   their integer parts. *)
toMachineLimit[limit_] := If[limit >= Developer`$MaxMachineInteger, Developer`$MaxMachineInteger, Floor[limit]];

(* The format is described in libSetReplace/WolframLanguageAPI.hpp. The result is {{token, ...}, events}, where tokens
   are lists of integers. *)
decodeEvolution[evolution_] := ModuleScope[
  {tokenCount, eventCount} = evolution[[;; 2]];
  {tokenLengths, eventRules, eventGenerations, eventInputCounts, eventOutputCounts, contents} =
    TakeList[evolution[[3 ;;]], {tokenCount, eventCount, eventCount, eventCount, eventCount, All}];
  {tokenAtoms, eventInputs} = TakeDrop[contents, Total[tokenLengths]];
  {TakeList[tokenAtoms, tokenLengths],
   (* Indices start from 0 in libSetReplace, and the initial event has rule -1. *)
   <|"EventRuleIndices" -> eventRules + 1,
     "EventInputs" -> TakeList[eventInputs + 1, eventInputCounts],
     "EventOutputs" -> TakeList[Range[tokenCount], eventOutputCounts],
     "EventGenerations" -> eventGenerations|>}
];
