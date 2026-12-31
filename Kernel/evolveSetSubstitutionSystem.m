Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["evolveSetSubstitutionSystem"]
PackageScope["decodeEvolution"]
PackageScope["toMachineLimit"]

(* This is the implementation of systems that replace sets of tokens. libSetReplace finds candidates for events based on
   how each token matches patterns for single tokens. The outputs are determined here by evaluating the rules.

   leftHandSides is a list of HoldComplete[pattern], where pattern should match everything that can be an input of a rule.
   instantiate[ruleIndex, {token, ...}] should yield a list of outputs for all ways to instantiate the rule. It is only
   called once for each candidate, and only if it is the next event unless its result is empty. *)

importLibSetReplaceFunction[
  "setSubstitutionSystemCreate" -> cpp$create,
  {Integer,                  (* system ID *)
   {Integer, 1, "Constant"}, (* number of variables in each pattern *)
   Integer,                  (* number of initial tokens *)
   {Integer, 1, "Constant"}, (* pattern matches of initial tokens *)
   {Integer, 1, "Constant"}, (* {max generation, max destroyer events} *)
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

evolveSetSubstitutionSystem[leftHandSides_, instantiate_, init_, parameters_] := Block[{
    matchFunctions, variableCounts, encodedTokens = <||>, valueIndices = <||>},
  Module[{
      patterns, compiledLeftHandSides, minInputCount, maxInputCount, system, systemID, tokens, remainingOutputs = <||>,
      eventCount = 0, terminationReason, match, ruleIndex, inputs, outputs},
    If[!$libSetReplaceAvailable, throw[Failure["noLibSetReplace", <||>]]];
    {patterns, compiledLeftHandSides} = compileLeftHandSides[leftHandSides];
    {variableCounts, matchFunctions} = If[patterns === {}, {{}, {}}, Transpose[tokenPatternMatches /@ patterns]];
    {minInputCount, maxInputCount} = {
      Max[Lookup[parameters, MinEventInputs, 0], Min[compiledLeftHandSides[[All, 1, 1]]]],
      Min[Lookup[parameters, MaxEventInputs, Infinity], Max[compiledLeftHandSides[[All, 1, 2]]]]};

    tokens = CreateDataStructure["DynamicArray", init];
    system = CreateManagedLibraryExpression["SetReplaceSetSubstitutionSystem", setSubstitutionSystem];
    systemID = ManagedLibraryExpressionID[system, "SetReplaceSetSubstitutionSystem"];
    checkLibraryResult @ cpp$create[
      systemID,
      variableCounts,
      Length[init],
      encodeTokens[init],
      toMachineLimit /@ Lookup[parameters, {MaxGeneration, MaxDestroyerEvents}],
      $eventOrder];

    terminationReason = Catch[
      While[True,
        If[eventCount >= Floor[parameters[MaxEvents]], Throw["MaxEvents", $$terminationReason]];
        (* Matches with fewer inputs go first, so rules for larger numbers of inputs are only added if there are no more
           matches with smaller ones. *)
        While[(match = checkLibraryResult @ cpp$nextMatch[systemID]) === {},
          If[minInputCount > Min[maxInputCount, tokens["Length"]], Throw["Complete", $$terminationReason]];
          MapIndexed[
            Function[{leftHandSide, index},
              checkLibraryResult[cpp$addRule[systemID, First[index] - 1, encodeNestedLists[#]]] & /@
                ruleInputs[leftHandSide, Ceiling[minInputCount]]],
            compiledLeftHandSides];
          minInputCount = Ceiling[minInputCount] + 1;
        ];
        ruleIndex = First[match];
        inputs = match[[3 ;;]] + 1;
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

checkLibraryResult[result_List] := result;
checkLibraryResult[Null] := Null;
checkLibraryResult[_] := throw[Failure["setSubstitutionFailed", <||>]];

(* This is {"InputCount", "SortedInputTokenIndices", "InputTokenIndices", "RuleIndex"}. The codes are in
   libSetReplace/OrderingSpec.hpp. *)
$eventOrder = {5, 0, 0, 0, 2, 0, 3, 0};

(* Tokens are encoded as described in setSubstitutionSystemCreate in libSetReplace/WolframLanguageAPI.hpp. *)

encodeTokens[tokens_] := Catenate[encodeToken /@ tokens];

encodeToken[token_] := Lookup[
  encodedTokens, Key[token], encodedTokens[token] = Catenate[encodeMatches[#[token]] & /@ matchFunctions]];

encodeMatches[matches_] := Prepend[valueIndex /@ Catenate[matches], Length[matches]];

(* Same as anyValue in libSetReplace *)
valueIndex[HoldComplete[]] := -1;
valueIndex[value_] := Lookup[valueIndices, value, valueIndices[value] = Length[valueIndices]];

(* libSetReplace only takes machine integers. Larger limits cannot be reached. Fractional ones allow the same events as
   their integer parts. *)
toMachineLimit[limit_] := If[limit >= Developer`$MaxMachineInteger, Developer`$MaxMachineInteger, Floor[limit]];

(* The format is described in libSetReplace/WolframLanguageAPI.hpp. The result is {{token, ...}, events}, where tokens are
   lists of integers. *)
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
