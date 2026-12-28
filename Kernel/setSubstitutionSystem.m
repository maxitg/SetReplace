Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["$SetReplaceMethods"]

(* This is a main function of the package. This function calls either C++ or Wolfram Language implementation, and can
   produce a WolframModelEvolutionObject that contains information about evolution of the network step-by-step.
   All SetReplace* and WolframModel functions use argument checks and implementation done here. *)

PackageScope["$eventOrderingFunctions"]
PackageScope["$eventSelectionFunctions"]

PackageScope["setReplaceRulesQ"]
PackageScope["stepCountQ"]
PackageScope["multiwayEventSelectionFunctionQ"]
PackageScope["setSubstitutionSystem"]

PackageScope["$stepSpecKeys"]
PackageScope["$maxEvents"]
PackageScope["$maxGenerationsLocal"]
PackageScope["$maxDestroyerEvents"]
PackageScope["$maxFinalVertices"]
PackageScope["$maxFinalVertexDegree"]
PackageScope["$maxFinalExpressions"]
PackageScope["$fixedPoint"]
PackageScope["$timeConstraint"]

PackageScope["$sortedExpressionIDs"]
PackageScope["$reverseSortedExpressionIDs"]
PackageScope["$expressionIDs"]
PackageScope["$ruleIndex"]
PackageScope["$any"]
PackageScope["$forward"]
PackageScope["$backward"]

PackageScope["$globalSpacelike"]
PackageScope["$spacelike"]

PackageScope["$sameInputSetIsomorphicOutputs"]

(* Termination reason values *)

$maxEvents = "MaxEvents";
$maxGenerationsLocal = "MaxGenerationsLocal";
$maxFinalVertices = "MaxFinalVertices";
$maxFinalVertexDegree = "MaxFinalVertexDegree";
$maxFinalExpressions = "MaxFinalExpressions";
$fixedPoint = "FixedPoint";
$timeConstraint = "TimeConstraint";

SetUsage @ "
$SetReplaceMethods gives the list of available values for Method option of SetReplace and related functions.
";

(* Argument Checks *)

(* Argument checks here produce messages for the caller which is specified as an argument. That is because
   setSubstitutionSystem is used by all SetReplace* and WolframModel functions, which need to produce their own
   messages.*)

(* Set is a list *)

General::setNotList =
  "The set specification `1` should be a List.";

setSubstitutionSystem[
    rules_, set_, stepSpec_, caller_, returnOnAbortQ_, o : OptionsPattern[]] := 0 /;
  !ListQ[set] &&
  Message[caller::setNotList, set];

(* Rules are valid *)

setReplaceRulesQ[rules_] :=
  MatchQ[rules, {(_Rule | _RuleDelayed)..} | _Rule | _RuleDelayed];

declareMessage[
  General::invalidRules, "The rule specification `rules` should be either a Rule, RuleDelayed, or a List of them."];

setSubstitutionSystem[
    rules_, set_, stepSpec_, caller_, returnOnAbortQ_, o : OptionsPattern[]] := 0 /;
  !setReplaceRulesQ[rules] &&
  Message[caller::invalidRules, rules];

(* Step count is valid *)

$stepSpecKeys = <|
  $maxEvents -> "MaxEvents",
  (* local means the evolution will keep running until no further matches can be made exceeding the max generation.
    This might result in a different evolution order. *)
  $maxGenerationsLocal -> "MaxGenerations",
  $maxDestroyerEvents -> "MaxDestroyerEvents",
  (* these are any level-2 expressions in the set, not just atoms. *)
  $maxFinalVertices -> "MaxVertices",
  $maxFinalVertexDegree -> "MaxVertexDegree",
  $maxFinalExpressions -> "MaxEdges"|>;

$stepSpecNamesInErrorMessage = <|
  $maxEvents -> "number of replacements",
  $maxGenerationsLocal -> "number of generations",
  $maxDestroyerEvents -> "number of destroyer events",
  $maxFinalVertices -> "number of vertices",
  $maxFinalVertexDegree -> "vertex degree",
  $maxFinalExpressions -> "number of edges"|>;

stepCountQ[n_] := IntegerQ[n] && n >= 0 || n == \[Infinity];

multiwayEventSelectionFunctionQ[None | $spacelike] = True;

multiwayEventSelectionFunctionQ[_] = False;

General::nonIntegerIterations =
  "The `1` `2` should be a non-negative integer or infinity.";

General::nonListExpressions =
  "Encountered expression `1` which is not a list, even though a constraint on vertices is specified.";

General::tooSmallStepLimit =
  "The maximum `1` `2` is smaller than that in initial condition `3`.";

General::multiwayFinalStepLimit =
  "The limit for the `1` is not supported for multiway systems.";

stepSpecQ[caller_, set_, spec_, eventSelectionFunction_] :=
  (* Check everything is a non-negative integer. *)
  And @@ KeyValueMap[
      If[stepCountQ[#2],
        True
      ,
        Message[caller::nonIntegerIterations, $stepSpecNamesInErrorMessage[#1], #2];
        False
      ] &,
      spec] &&
  (* Check vertices make sense if vertex constraints are specified. *)
  If[(MissingQ[spec[$maxFinalVertices]] && MissingQ[spec[$maxFinalVertexDegree]]) || AllTrue[set, ListQ],
    True
  ,
    Message[caller::nonListExpressions, SelectFirst[set, Not @* ListQ]];
    False
  ] &&
  (* Check initial condition does not violate the limits already. *)
  And @@ (
      If[Lookup[spec, #1, Infinity] >= #2,
        True
      ,
        Message[caller::tooSmallStepLimit, $stepSpecNamesInErrorMessage[#1], spec[#1], #2];
        False
      ] & @@@ {
    {$maxFinalVertices, If[MissingQ[spec[$maxFinalVertices]], 0, Length[Union[Catenate[set]]]]},
    {$maxFinalVertexDegree, If[MissingQ[spec[$maxFinalVertexDegree]], 0, Max[Counts[Catenate[Union /@ set]]]]},
    {$maxFinalExpressions, Length[set]}}) &&
  (* Check final step constraints are not requested for a multiway system *)
  (!multiwayEventSelectionFunctionQ[eventSelectionFunction] ||
    (* with at most one destroyer event per expression, there is only one history *)
    Lookup[spec, $maxDestroyerEvents, Infinity] <= 1 ||
    AllTrue[
      {$maxFinalVertices, $maxFinalExpressions, $maxFinalVertexDegree},
      If[spec[#] === Infinity || MissingQ[spec[#]],
        True
      ,
        Message[caller::multiwayFinalStepLimit, $stepSpecNamesInErrorMessage[#]];
        False
      ] &]);

(* Method is valid *)

$cppMethod = "LowLevel";
$wlMethod = "Symbolic";

$SetReplaceMethods = {Automatic, $cppMethod, $wlMethod};

General::invalidMethod =
  "Method should be one of " <> listToSentence[$SetReplaceMethods] <> ".";

setSubstitutionSystem[
    rules_, set_, stepSpec_, caller_, returnOnAbortQ_, o : OptionsPattern[]] := 0 /;
  !MatchQ[OptionValue[Method], Alternatives @@ $SetReplaceMethods] &&
  Message[caller::invalidMethod];

(* TimeConstraint is valid *)

setSubstitutionSystem[
    rules_, set_, stepSpec_, caller_, returnOnAbortQ_, o : OptionsPattern[]] := 0 /;
  !MatchQ[OptionValue[TimeConstraint], _ ? (# > 0 &)] &&
  Message[caller::timc, OptionValue[TimeConstraint]];

(* EventOrderingFunction is valid *)

$eventOrderingFunctions = <|
  "OldestEdge" -> {$sortedExpressionIDs, $forward},
  "LeastOldEdge" -> {$sortedExpressionIDs, $backward},
  "LeastRecentEdge" -> {$reverseSortedExpressionIDs, $forward},
  "NewestEdge" -> {$reverseSortedExpressionIDs, $backward},
  "RuleOrdering" -> {$expressionIDs, $forward},
  "ReverseRuleOrdering" -> {$expressionIDs, $backward},
  "RuleIndex" -> {$ruleIndex, $forward},
  "ReverseRuleIndex" -> {$ruleIndex, $backward},
  "Random" -> Nothing, (* Random is done automatically in C++ if no more sorting is available *)
  "Any" -> {$any, $forward} (* OrderingDirection here doesn't do anything *)
|>;

(* This applies only to C++ due to #158, WL code uses similar order but does not apply "LeastRecentEdge" correctly. *)
$eventOrderingFunctionDefault = $eventOrderingFunctions /@ {"LeastRecentEdge", "RuleOrdering", "RuleIndex"};

parseEventOrderingFunction[caller_, Automatic] := $eventOrderingFunctionDefault;

parseEventOrderingFunction[caller_, s_String] := parseEventOrderingFunction[caller, {s}];

parseEventOrderingFunction[caller_, func : {(Alternatives @@ Keys[$eventOrderingFunctions])...}] /;
    !FreeQ[func, "Random"] :=
  parseEventOrderingFunction[caller, func[[1 ;; FirstPosition[func, "Random"][[1]] - 1]]];

parseEventOrderingFunction[caller_, func : {(Alternatives @@ Keys[$eventOrderingFunctions])...}] /;
    !FreeQ[func, "Any"] && FirstPosition[func, "Any"][[1]] != Length[func] :=
    parseEventOrderingFunction[caller, func[[1 ;; FirstPosition[func, "Any"][[1]]]]];

parseEventOrderingFunction[caller_, func : {(Alternatives @@ Keys[$eventOrderingFunctions])...}] /;
    FreeQ[func, "Random"] :=
  $eventOrderingFunctions /@ func;

General::invalidEventOrdering = "EventOrderingFunction `1` should be one of `2`, or a list of them by priority.";

parseEventOrderingFunction[caller_, func_] := (
  Message[caller::invalidEventOrdering, func, Keys[$eventOrderingFunctions]];
  $Failed
);

(* String-valued parameter is valid *)

$eventSelectionFunctions = <|
  "GlobalSpacelike" -> $globalSpacelike,
  None -> None, (* match-all local multiway *)
  "MultiwaySpacelike" -> $spacelike (* enumerates all possible "GlobalSpacelike" evolutions *)
|>;

$eventDeduplications = <|
  None -> None,
  "SameInputSetIsomorphicOutputs" -> $sameInputSetIsomorphicOutputs
|>;

parseParameterValue[caller_, name_, value_, association_] /; KeyMemberQ[association, value] := association[value];

General::invalidParameterValue = "`1` `2` should be one of `3`.";

parseParameterValue[caller_, name_, value_, association_] := (
  Message[caller::invalidParameterValue, name, value, Keys[association]];
  $Failed
);

(* Checks if a rule that can be understood by C++ code. Will be generalized in the future until simply returns True. *)

SetAttributes[inertCondition, HoldAll];

simpleRuleQ[rule_] := inertConditionSimpleRuleQ[rule /. Condition -> inertCondition];

(* AtomQ without evaluation, which can have side effects (e.g., assignments in Module[{x = 1}, ...]). *)
SetAttributes[unevaluatedAtomQ, HoldAllComplete];
unevaluatedAtomQ[expr_] := AtomQ[Unevaluated[expr]];

(* Left-hand side of the rule must refer either to specific atoms, *)
SetAttributes[atomPatternQ, HoldAllComplete];
atomPatternQ[pattern_ ? unevaluatedAtomQ] := True;

(* or to patterns referring to one atom at-a-time. Pattern names are not evaluated, as they might have global values. *)
atomPatternQ[Verbatim[Pattern][_Symbol, Verbatim[Blank][]]] := True;

atomPatternQ[_] := False;

(* Expressions that evaluate to the same value every time, so C++ code can evaluate them once and use the value as a
   vertex: atoms, such as numbers or strings, built-in constants such as I or Pi, symbols without values or with
   constant values (e.g., x = 0), as other values can change (e.g., r := RandomInteger[10]), and numeric expressions
   such as 1/2 or Pi/2. Expressions such as Unique[] or RandomReal[] are not, even if they evaluate to atoms or numbers.
   Anything else is not either, as freezing a value that should change gives wrong results without a message. *)
SetAttributes[{deterministicQ, deterministicNumericQ, numericConstantQ, builtInQ}, HoldAllComplete];

(* Built-in symbols, whose definitions, if any, are read-protected. System` symbols without a built-in meaning, such as
   CirclePlus or Diamond, can have user definitions, which are not, even if users protect them. *)
builtInQ[symbol_Symbol] := Context[symbol] === "System`" && (MemberQ[Attributes[symbol], ReadProtected] ||
  Quiet[OwnValues[symbol]] === {} && Quiet[DownValues[symbol]] === {});

(* Symbols whose own values deterministicQ is checking. *)
$symbolsWithCheckedValues = {};

(* I is locked and read-protected, so its values cannot be read. *)
deterministicQ[I] = True;

(* Not a vertex, as lists drop it. *)
deterministicQ[Nothing] = False;

deterministicQ[symbol_Symbol] := Which[
  (* Built-in constants, such as Pi or Degree. *)
  builtInQ[symbol] && MemberQ[Attributes[symbol], Constant], True,
  (* Symbols that functions return on failure. *)
  MatchQ[HoldComplete[symbol], HoldComplete[$Failed | $Aborted | $Canceled | $TimedOut]], True,
  (* Kernel variables, such as $ModuleNumber or $Line, change as the kernel runs, and need not have readable values. *)
  Context[symbol] === "System`" && StringStartsQ[SymbolName[Unevaluated[symbol]], "$"], False,
  (* Up values can change expressions with the symbol (e.g., c + 1), and so can numerical values (e.g., c + 1.). *)
  Quiet[UpValues[symbol]] =!= {} || Quiet[NValues[symbol]] =!= {}, False,
  (* No user code runs while C++ code evolves the system, so own values that are constants (e.g., x = 0 or y := 1/2)
     cannot change. Inside its own value, a symbol is not constant, so that the check of cycles (e.g., y := 1 + y)
     ends. Values that cannot be read (e.g., of locked read-protected symbols) can change, and so can conditional ones
     (e.g., c /; EvenQ[++n] := 0). *)
  True, !MemberQ[$symbolsWithCheckedValues, HoldComplete[symbol]] && Replace[Quiet[OwnValues[symbol]], {
    {} -> True,
    {Verbatim[HoldPattern][_Symbol] :> value_} :> Block[
      {$symbolsWithCheckedValues = Append[$symbolsWithCheckedValues, HoldComplete[symbol]]}, deterministicQ[value]],
    _ -> False}]];

(* Other atoms, such as numbers, strings or associations. *)
deterministicQ[_ ? unevaluatedAtomQ] := True;

(* Built-in numeric functions, such as Times or Sin, of numbers and numeric constants. Other functions can have the
   NumericFunction attribute and still give a new value each time. *)
deterministicQ[function_Symbol[args___]] :=
  builtInQ[function] && MemberQ[Attributes[function], NumericFunction] &&
    MatchQ[HoldComplete[args], HoldComplete[___ ? deterministicNumericQ]];

deterministicQ[_] := False;

(* Constants that are numbers. deterministicQ comes first, as NumericQ runs up values (e.g.,
   UpValues[c] = {HoldPattern[NumericQ[c]] :> ...}). *)
deterministicNumericQ[expr_] := deterministicQ[expr] && numericConstantQ[expr];

(* Works around a Wolfram Language weed: NumericQ gives False for unevaluated numeric expressions such as
   Unevaluated[1/2] and Unevaluated[I], although its documentation says they are numeric. So only atoms go to NumericQ,
   and constants made with numeric functions are numeric, as deterministicQ only accepts numeric arguments for them. *)
numericConstantQ[I] = True;

(* A symbol with a constant own value is numeric if the value is (e.g., k + 1 with k = 5), even if NumericQ gives True
   for the symbol (e.g., Max[c] with NumericQ[c] = True and c = <|"a" :> ++n|> takes the values of c). *)
numericConstantQ[symbol_Symbol] := Replace[Quiet[OwnValues[symbol]], {
  {Verbatim[HoldPattern][_Symbol] :> value_} :> numericConstantQ[value],
  _ :> NumericQ[Unevaluated[symbol]]}];

numericConstantQ[atom_ ? unevaluatedAtomQ] := NumericQ[Unevaluated[atom]];

numericConstantQ[_] := True;

inertConditionSimpleRuleQ[
    (* empty expressions/subsets are not supported in the input, conditions are not supported *)
    inertCondition[left : {{__ ? atomPatternQ}..}, True]
    :> Module[newAtoms : {___Symbol}, right : {{___}...}]] := Module[{p, patternNames, moduleVariables, localAtoms},
  (* Output elements other than pattern names and Module variables must be deterministic. C++ code evaluates them once,
     so expressions cannot contain pattern names or Module variables either (e.g., x + 1 or Sin[1] with a pattern named
     Sin). Atoms can, as matched values are not substituted into them (e.g., <|"a" -> x|>). The search for them starts
     at level 2, below the HoldComplete wrapper. HoldComplete rather than Hold, which evaluates Evaluate[...] among its
     arguments. *)
  patternNames = Cases[HoldComplete[left], Verbatim[Pattern][name_, _] :> HoldComplete[name], {3}];
  moduleVariables = Map[HoldComplete, HoldComplete[newAtoms], {2}][[1]];
  localAtoms = Join[patternNames, moduleVariables];
  (* A Module variable named like a pattern makes a new vertex, but C++ code would use the matched one. *)
  DisjointQ[patternNames, moduleVariables] && AllTrue[
    Complement[Catenate[Map[HoldComplete, HoldComplete[right], {3}][[1]]], localAtoms],
    (Apply[unevaluatedAtomQ, #] ||
        ContainsNone[Cases[#, symbol_Symbol :> HoldComplete[symbol], {2, Infinity}, Heads -> True], localAtoms]) &&
      Apply[deterministicQ, #] &] &&
  ConnectedGraphQ @ Graph[
    Flatten[Apply[
        UndirectedEdge,
        (Partition[#, 2, 1] & /@ (Append[#, #[[1]]] &) /@ left),
        {2}]]
      /. Verbatim[Pattern][name_, _] :> p[HoldComplete[name]]]
];

inertConditionSimpleRuleQ[___] := False;

(* This function accepts both the number of generations and the number of steps as an input, and runs until the first
   of the two is reached. it also takes a caller function as an argument, which is used for message generation. *)

Options[setSubstitutionSystem] = {
  Method -> Automatic,
  TimeConstraint -> Infinity,
  "EventOrderingFunction" -> Automatic,
  "EventSelectionFunction" -> "GlobalSpacelike",
  "EventDeduplication" -> None
};

(* It automatically switches between WL and C++ implementations *)

General::symbOrdering = "Custom event ordering, selection and deduplication are not supported for symbolic method.";

General::noLowLevel =
  "Low level implementation was not compiled for your system type.";

General::lowLevelNotImplemented =
  "Low level implementation is only available for local rules and sets of lists (hypergraphs), " <>
  "and only if rule outputs are pattern names, Module variables or constants such as 1/2, not values that can change.";

General::symbNotImplemented =
  "Custom event ordering, selection and deduplication are only available for local rules and sets of lists " <>
  "(hypergraphs), and only if rule outputs are pattern names, Module variables or constants such as 1/2, not " <>
  "values that can change.";

setSubstitutionSystem[
      rules_ ? setReplaceRulesQ,
      set_List,
      stepSpec_,
      caller_,
      returnOnAbortQ_,
      o : OptionsPattern[]] /;
        stepSpecQ[
          caller,
          set,
          stepSpec,
          Replace[OptionValue[setSubstitutionSystem, {o}, "EventSelectionFunction"], $eventSelectionFunctions]
        ] := ModuleScope[
  method = OptionValue[Method];
  timeConstraint = OptionValue[TimeConstraint];
  eventOrderingFunction = parseEventOrderingFunction[caller, OptionValue["EventOrderingFunction"]];
  eventSelectionFunction = parseParameterValue[
    caller, "EventSelectionFunction", OptionValue["EventSelectionFunction"], $eventSelectionFunctions];
  eventDeduplication = parseParameterValue[
    caller, "EventDeduplication", OptionValue["EventDeduplication"], $eventDeduplications];
  symbolicEvaluationSupportedQ = OptionValue["EventOrderingFunction"] === Automatic &&
                                 OptionValue["EventSelectionFunction"] === "GlobalSpacelike" &&
                                 OptionValue["EventDeduplication"] === None;
  failedQ = False;
  If[eventOrderingFunction === $Failed || eventSelectionFunction === $Failed || eventDeduplication === $Failed,
    Return[$Failed]
  ];
  If[!symbolicEvaluationSupportedQ && method === "Symbolic",
    Message[caller::symbOrdering];
    Return[$Failed]
  ];
  If[(timeConstraint > 0) =!= True, Return[$Failed]];
  canonicalRules = toCanonicalRules[rules];
  If[MatchQ[method, Automatic | $cppMethod]
      && MatchQ[set, {{___}...}]
      && MatchQ[canonicalRules, {___ ? simpleRuleQ}],
    If[$libSetReplaceAvailable,
      Return[
        setSubstitutionSystem$cpp[
          caller, rules, set, stepSpec, returnOnAbortQ, timeConstraint, eventOrderingFunction, eventSelectionFunction,
          eventDeduplication]]
    ]
  ];
  If[MatchQ[method, $cppMethod],
    failedQ = True;
    If[!$libSetReplaceAvailable,
      Message[caller::noLowLevel]
    ,
      Message[caller::lowLevelNotImplemented]
    ]
  ];
  If[failedQ || !MatchQ[OptionValue[Method], Alternatives @@ $SetReplaceMethods],
    $Failed
  ,
    If[!symbolicEvaluationSupportedQ,
      Message[caller::symbNotImplemented];
      Return[$Failed]
    ];
    setSubstitutionSystem$wl[caller, rules, set, stepSpec, returnOnAbortQ, timeConstraint]
  ]
];
