Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["MultisetSubstitutionSystem"]

PackageScope["multisetRuleInputCountRange"]

SetUsage @ "
MultisetSubstitutionSystem[{pattern$1, pattern$2, $$} :> output$] is a rewriting system that replaces subsets with \
elements matching pattern$1, pattern$2, $$ by a list produced by evaluating output$, where pattern$i can be matched in \
any order.
MultisetSubstitutionSystem should be used as the first argument in functions such as GenerateMultihistory.
";

SyntaxInformation[MultisetSubstitutionSystem] = {"ArgumentsPattern" -> {rules_}};

declareSystem[MultisetSubstitutionSystem,
              generateMultisetSubstitutionSystem,
              _List,
              {MaxGeneration, MaxDestroyerEvents, MinEventInputs, MaxEventInputs, MaxEvents},
              True];

generateMultisetSubstitutionSystem[MultisetSubstitutionSystem[rawRules___], init_, parameters_] := Block[{
    expressions, eventRuleIndices, eventInputs, eventOutputs, eventGenerations, expressionCreatorEvents,
    expressionDestroyerEventCounts, destroyerChoices, instantiationCounts, instantiations},
  Module[{rules, ruleInputCountRanges, maxGeneration, maxDestroyerEvents, minEventInputs, maxEventInputs, maxEvents,
          terminationReason},
    rules = parseRules[rawRules];
    ruleInputCountRanges = multisetRuleInputCountRange /@ rules;
    {maxGeneration, maxDestroyerEvents, minEventInputs, maxEventInputs, maxEvents} = Values @ parameters;
    minEventInputs = Max[minEventInputs, Min[ruleInputCountRanges[[All, 1]]]];
    maxEventInputs = Min[maxEventInputs, Max[ruleInputCountRanges[[All, 2]]]];

    (* "HashTable" is causing memory leaks, so we are using Data`UnorderedAssociation instead. *)

    expressions = CreateDataStructure["DynamicArray", init];
    eventRuleIndices = CreateDataStructure["DynamicArray", {0}]; (* the first event is the initial event *)
    eventInputs = CreateDataStructure["DynamicArray", {{}}];
    eventOutputs = CreateDataStructure["DynamicArray", {Range @ Length @ init}];
    eventGenerations = CreateDataStructure["DynamicArray", {0}];
    expressionCreatorEvents = CreateDataStructure["DynamicArray", ConstantArray[1, Length @ init]];
    expressionDestroyerEventCounts = CreateDataStructure["DynamicArray", ConstantArray[0, Length @ init]];
    (* destroyerChoices[eventID][expressionID] -> eventID. See libSetReplace/Event.cpp for more information. *)
    destroyerChoices = CreateDataStructure["DynamicArray", {Data`UnorderedAssociation[]}];
    (* The numbers of times ordered sequences of event inputs were instantiated. This might be larger than 1 in
       left-hand sides of rules such as {a__, b__}. `All` means no further instantiations are possible. *)
    instantiationCounts = Data`UnorderedAssociation[];
    (* This stores possible instantiations for particular ordered sequences of input expressions. The instantiations are
       stored at the time of matching and are deleted once all possible instantiations are turned into events. This
       avoids the need to evaluate the same right-hand sides of rules multiple times. *)
    instantiations = Data`UnorderedAssociation[];

    (* Data structures are modified in-place. If the system runs out of matches, it throws an exception. *)
    terminationReason = Catch[
      Do[
        evaluateSingleEvent[rules, maxGeneration, maxDestroyerEvents, minEventInputs, maxEventInputs],
          Replace[maxEvents, Infinity -> 2^63 - 1]];
      "MaxEvents"
    ,
      $$terminationReason
    ];

    Multihistory[
      SetReplaceType[MultisetSubstitutionSystem, 0],
      <|"Rules" -> rules,
        "TerminationReason" -> terminationReason,
        "Expressions" -> expressions,
        "EventRuleIndices" -> eventRuleIndices,
        "EventInputs" -> eventInputs,
        "EventOutputs" -> eventOutputs,
        "EventGenerations" -> eventGenerations,
        "ExpressionCreatorEvents" -> expressionCreatorEvents,
        "ExpressionDestroyerEventCounts" -> expressionDestroyerEventCounts,
        "DestroyerChoices" -> destroyerChoices,
        "InstantiationCounts" -> instantiationCounts,
        "Instantiations" -> instantiations|>]
]];

(* Evaluation *)

evaluateSingleEvent[
    rules_, maxGeneration_, maxDestroyerEvents_, minEventInputs_, maxEventInputs_] := ModuleScope[
  {ruleIndex, matchedExpressions} = findMatch[rules, maxGeneration, maxDestroyerEvents, minEventInputs, maxEventInputs];
  createEvent[ruleIndex, matchedExpressions]
];

(* Matching *)

findMatch[rules_, maxGeneration_, maxDestroyerEvents_, minEventInputs_, maxEventInputs_] := ModuleScope[
  If[minEventInputs === Infinity || minEventInputs > maxEventInputs, Throw["Complete", $$terminationReason]];
  eventInputsCountRange = {minEventInputs, Min[maxEventInputs, expressions["Length"]]};
  subsetCount = With[{n = expressions["Length"], a = eventInputsCountRange[[1]], b = eventInputsCountRange[[2]]},
    (* Sum[Binomial[n, k], {k, a, b}] *)
    Binomial[n, a] * Hypergeometric2F1[1, a - n, 1 + a, -1] -
      Binomial[n, 1 + b] * Hypergeometric2F1[1, 1 + b - n, 2 + b, -1]
  ];

  (* Matching is currently rather inefficient, because it enumerates all subsets no matter what.
     Three things need to happen to make it faster:
     1. We need to do some rule introspection to determine what to search for. For example, for some rules, we can
        automatically determine the number of input expressions, in which case we don't have to enumerate all subsets
        anymore. We can also make an atoms index for some rules (like we do in Matcher of libSetReplace). In this case,
        we can avoid searching entire subtrees if we see some expressions as non-intersecting.
     2. We need to skip expressions from matching based on metadata. For example, we shouldn't continue matching groups
        that are not spacelike or have exceeding generations or destroyer event count.
     3. We need to save partial searching results. They can probably be saved as non-intersecting ranges. Note that they
        have to be ranges because adding new expressions will introduce gaps in the sequence of matches ordered
        according to some (but not all) ordering functions. This new data structure will replace instantiationCounts
        which currently uses unnecessarily large amount of memory by storing each tried match individually. *)
  ScopeVariable[subsetIndex, possibleMatch, ruleIndex];
  Do[
    If[Lookup[instantiationCounts, Key[{ruleIndex, possibleMatch}], 0] =!= All &&
        AllTrue[expressionDestroyerEventCounts["Part", #] & /@ possibleMatch, # < maxDestroyerEvents &] &&
        AllTrue[possibleMatch, eventGenerations["Part", expressionCreatorEvents["Part", #]] < maxGeneration &] &&
        createInstantiationsIfPossible[rules][ruleIndex, possibleMatch],
      Return[{ruleIndex, possibleMatch}, Module]
    ];
  ,
    {subsetIndex, 1, Min[subsetCount, 2 ^ 63 - 1]},
    {possibleMatch, Permutations[First @ Subsets[Range @ expressions["Length"], eventInputsCountRange, {subsetIndex}]]},
    {ruleIndex, Range @ Length @ rules}
  ];
  Throw["Complete", $$terminationReason];
];

declareMessage[General::ruleInstantiationMessage,
               "Messages encountered while instantiating the rule `rule` for inputs `inputs`."];
declareMessage[General::ruleOutputNotList, "Rule `rule` for inputs `inputs` did not generate a List."];

(* This checks if possibleMatch matches the rules and that its expressions are spacelike separated. If so, it generates
   the instantiations, and returns True. If the match is not possible, adds All to instantiationCounts to avoid checking
   the same potential match in the future. *)
createInstantiationsIfPossible[rules_][ruleIndex_, possibleMatch_] := ModuleScope[
  ruleInputContents = expressions["Part", #] & /@ possibleMatch;
  Check[
    outputs = Lookup[instantiations,
                     Key[{ruleIndex, possibleMatch}],
                     ReplaceList[expressions["Part", #] & /@ possibleMatch, rules[[ruleIndex]]]];
  ,
    throw[Failure[
      "ruleInstantiationMessage",
      <|"rule" -> rules[[ruleIndex]], "inputs" -> ruleInputContents|>]];
  ];
  If[!ListQ[#],
    throw[Failure["ruleOutputNotList", <|"rule" -> rules[[ruleIndex]], "inputs" -> ruleInputContents|>]]
  ] & /@ outputs;
  If[KeyExistsQ[instantiations, {ruleIndex, possibleMatch}],
    (* We already checked by this point that additional instantiations remain *)
    True
  ,
    If[Length[outputs] > 0 && spacelikeExpressionsQ[possibleMatch],
      instantiations[{ruleIndex, possibleMatch}] = outputs;
      True
    ,
      instantiationCounts[{ruleIndex, possibleMatch}] = All;
      False
    ]
  ]
];

spacelikeExpressionsQ[expressions_] := ModuleScope[
  AllTrue[
    Subsets[expressions, {2}], expressionsSeparation @@ # === "Spacelike" &]
];

expressionsSeparation[firstExpression_, secondExpression_] := ModuleScope[
  If[firstExpression === secondExpression, Return["Identical", Module]];

  {firstDestroyerChoices, secondDestroyerChoices} =
    destroyerChoices["Part", expressionCreatorEvents["Part", #]] & /@ {firstExpression, secondExpression};

  If[KeyExistsQ[firstDestroyerChoices, secondExpression] || KeyExistsQ[secondDestroyerChoices, firstExpression],
    Return["Timelike", Module]
  ];

  KeyValueMap[Function[{expression, chosenEvent},
    If[KeyExistsQ[secondDestroyerChoices, expression] && secondDestroyerChoices[expression] =!= chosenEvent,
      Return["Branchlike", Module];
    ];
  ], firstDestroyerChoices];
  "Spacelike"
];

createEvent[ruleIndex_, matchedExpressions_] := ModuleScope[
  ruleInputContents = expressions["Part", #] & /@ matchedExpressions;
  possibleOutputs = instantiations[{ruleIndex, matchedExpressions}];
  possibleMatchCount = Length[possibleOutputs];
  currentInstantiationIndex = Lookup[instantiationCounts, Key[{ruleIndex, matchedExpressions}], 0] + 1;
  outputExpressions = possibleOutputs[[currentInstantiationIndex]];
  expressions["Append", #] & /@ outputExpressions;

  eventRuleIndices["Append", ruleIndex];
  eventInputs["Append", matchedExpressions];
  instantiationCounts[{ruleIndex, matchedExpressions}] =
    If[currentInstantiationIndex === possibleMatchCount, All, currentInstantiationIndex];
  (* Need a nested list because KeyDropFrom interprets {ruleIndex, matchedExpressions} as two keys otherwise. *)
  If[currentInstantiationIndex === possibleMatchCount,
    KeyDropFrom[instantiations, Key[{ruleIndex, matchedExpressions}]]
  ];
  eventOutputs["Append", Range[expressions["Length"] - Length[outputExpressions] + 1, expressions["Length"]]];

  inputExpressionCreatorEvents = expressionCreatorEvents["Part", #] & /@ matchedExpressions;
  inputExpressionGenerations = eventGenerations["Part", #] & /@ inputExpressionCreatorEvents;
  eventGenerations["Append", Max[inputExpressionGenerations, -1] + 1];

  Do[expressionCreatorEvents["Append", eventRuleIndices["Length"]], Length[outputExpressions]];

  Do[expressionDestroyerEventCounts["Append", 0], Length[outputExpressions]];
  Scan[
    expressionDestroyerEventCounts["SetPart", #, expressionDestroyerEventCounts["Part", #] + 1] &, matchedExpressions];

  newDestroyerChoices = Data`UnorderedAssociation[];
  Scan[(
    newDestroyerChoices[#] = eventRuleIndices["Length"];
    inputEvent = expressionCreatorEvents["Part", #];
    KeyValueMap[Function[{expression, chosenEvent},
      newDestroyerChoices[expression] = chosenEvent;
    ], destroyerChoices["Part", inputEvent]];
  ) &, matchedExpressions];
  destroyerChoices["Append", newDestroyerChoices];
];

(* Parsing *)

$singleRulePattern = _Rule | _RuleDelayed;
parseRules[rawRules : $singleRulePattern] := {rawRules};
parseRules[rawRules : {$singleRulePattern...}] := rawRules;
declareMessage[General::invalidMultisetRules, "Rules `rules` must be a Rule, a RuleDelayed or a List of them."];
parseRules[rawRules_] := throw[Failure["invalidMultisetRules", <|"rules" -> rawRules|>]];
parseRules[rawRules___] /; !CheckArguments[MultisetSubstitutionSystem[rawRules], 1] := throw[Failure[None, <||>]];

(* A public property for this is proposed in #772. A range that is not a pair of integers or Infinity becomes
   {0, Infinity}, so that a non-numeric bound does not get into the input count range of the whole system. *)
multisetRuleInputCountRange[rule_] :=
  Replace[inputCountRange[rule], Except[{Repeated[_Integer ? NonNegative | Infinity, {2}]}] -> {0, Infinity}];

inputCountRange[(input_ :> _) | (input_ -> _)] := inputCountRange[input];
inputCountRange[Verbatim[HoldPattern][input_List]] :=
  Total[Append[ReleaseHold @ Map[sequencePatternLengthRange, Hold[input], {2}], {0, 0}]];
inputCountRange[input_List] := inputCountRange[HoldPattern[input]];
inputCountRange[Verbatim[Alternatives][patterns__]] := MinMax[inputCountRange /@ {patterns}];
inputCountRange[(Verbatim[Condition] | Verbatim[PatternTest])[input_, _]] := inputCountRange[input];
inputCountRange[Verbatim[Pattern][_, obj_]] := inputCountRange[obj];
inputCountRange[Verbatim[Except][_, p_]] := inputCountRange[p];
inputCountRange[Verbatim[Verbatim][p_List]] := ConstantArray[Length[p], 2];
inputCountRange[_] := {0, Infinity};

(* We need to hold the pattern from now on because sequencePatternLengthRange may be called from inside HoldPattern.
   HoldAllComplete also keeps Evaluate[...] unevaluated, and a held Sequence[...] a single argument. The latter never
   matches, because tokens are elements of evaluated lists, which cannot contain Sequence expressions. *)

Attributes[sequencePatternLengthRange] := {HoldAllComplete};

sequencePatternLengthRange[_Sequence] := {Infinity, 0};

(* Here we enumerate all possible WL pattern constructs from https://reference.wolfram.com/language/guide/Patterns.html.
   If a pattern construct has incorrect syntax, we return {Infinity, 0}, which means nothing can be matched. *)

sequencePatternLengthRange[Verbatim[Pattern][_, obj_]] := sequencePatternLengthRange[obj];
sequencePatternLengthRange[Verbatim[Pattern][___]] := {Infinity, 0};

sequencePatternLengthRange[_Blank] := {1, 1};
sequencePatternLengthRange[_BlankSequence] := {1, Infinity};
sequencePatternLengthRange[_BlankNullSequence] := {0, Infinity};
(* A one-argument Except in Alternatives can match sequences of any length, depending on the other branches. *)
sequencePatternLengthRange[Verbatim[Alternatives][p__]] := If[Or @@ (sequenceExceptQ /@ HoldComplete[p]),
  {0, Infinity}
,
  MinMax[ReleaseHold @ Map[sequencePatternLengthRange, Hold[{p}], {2}]]
];
sequencePatternLengthRange[Verbatim[Alternatives][]] := {Infinity, 0}; (* this does not match to anything *)

(* This looks for a one-argument Except inside pattern constructs, but not inside ordinary expressions like f[...]. *)
Attributes[sequenceExceptQ] = {HoldAllComplete};
sequenceExceptQ[Verbatim[Except][_]] := True;
sequenceExceptQ[(Verbatim[Pattern] | Verbatim[Alternatives] | Verbatim[Repeated] | Verbatim[RepeatedNull] |
    Verbatim[Except] | Verbatim[Longest] | Verbatim[Shortest] | Verbatim[PatternSequence] |
    Verbatim[OrderlessPatternSequence] | Verbatim[HoldPattern] | Verbatim[Literal] | Verbatim[Condition] |
    Verbatim[PatternTest] | Verbatim[Optional] | Verbatim[IgnoringInactive])[args___]] :=
  Or @@ (sequenceExceptQ /@ HoldComplete[args]);
sequenceExceptQ[_] := False;

zeroPreferenceProduct[0, _] := 0;
zeroPreferenceProduct[_, 0] := 0;
zeroPreferenceProduct[a_, b_] := a * b;
zeroPreferenceProduct[{a_, b_}, {c_, d_}] := {zeroPreferenceProduct[a, c], zeroPreferenceProduct[b, d]};

(* The matcher does not evaluate counts either, so 1 + 1 is not a count, but the symbol Infinity is. *)
Attributes[repeatCountQ] = Attributes[maxRepeatCountQ] = {HoldAllComplete};
repeatCountQ[n_] := MatchQ[Unevaluated[n], _Integer ? NonNegative];
maxRepeatCountQ[n_] := repeatCountQ[n] || MatchQ[Unevaluated[n], HoldPattern[Infinity] | DirectedInfinity[1]];

sequencePatternLengthRange[Verbatim[Repeated][p_]] := {Min @ sequencePatternLengthRange[p], Infinity};
sequencePatternLengthRange[Verbatim[RepeatedNull][_]] := {0, Infinity};
(* A maximum count of 0 can still let one repetition match next to optional elements, as in
   {RepeatedNull[f[__ : 1], 0], x_.}, so it counts as a maximum of 1. *)
sequencePatternLengthRange[Verbatim[Repeated][p_, {0} | {0, 0}]] := {0, Max @ sequencePatternLengthRange[p]};
sequencePatternLengthRange[Verbatim[RepeatedNull][p_, 0 | {0} | {0, 0}]] := {0, Max @ sequencePatternLengthRange[p]};
(* Plain heads (rather than an Alternatives head) let the kernel sort these before the max_ definitions below. Counts
   other than non-negative integers (and Infinity as a maximum) match nothing, so they go to the definitions below. *)
sequencePatternLengthRange[Verbatim[Repeated][p_, {min_, max_}]] /; repeatCountQ[min] && maxRepeatCountQ[max] :=
  zeroPreferenceProduct[{min, max}, sequencePatternLengthRange[p]];
sequencePatternLengthRange[Verbatim[RepeatedNull][p_, {min_, max_}]] /; repeatCountQ[min] && maxRepeatCountQ[max] :=
  zeroPreferenceProduct[{min, max}, sequencePatternLengthRange[p]];
sequencePatternLengthRange[Verbatim[Repeated][p_, {n_}]] /; repeatCountQ[n] :=
  zeroPreferenceProduct[{n, n}, sequencePatternLengthRange[p]];
sequencePatternLengthRange[Verbatim[RepeatedNull][p_, {n_}]] /; repeatCountQ[n] :=
  zeroPreferenceProduct[{n, n}, sequencePatternLengthRange[p]];
sequencePatternLengthRange[Verbatim[Repeated][p_, max_]] /; maxRepeatCountQ[max] :=
  zeroPreferenceProduct[{1, max}, sequencePatternLengthRange[p]];
sequencePatternLengthRange[Verbatim[RepeatedNull][p_, max_]] /; maxRepeatCountQ[max] :=
  {0, zeroPreferenceProduct[max, Max @ sequencePatternLengthRange[p]]};
sequencePatternLengthRange[Verbatim[Repeated][___]] := {Infinity, 0};
sequencePatternLengthRange[Verbatim[RepeatedNull][___]] := {Infinity, 0};

(* Variable-length sequences are not allowed as a second argument to Except. *)
sequencePatternLengthRange[_Except] := {1, 1};

(* The second argument of Longest and Shortest is a priority, which the kernel does not validate. *)
sequencePatternLengthRange[Verbatim[Longest][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Longest][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Longest][___]] := {Infinity, 0};
sequencePatternLengthRange[Verbatim[Shortest][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Shortest][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Shortest][___]] := {Infinity, 0};

sequencePatternLengthRange[_OptionsPattern] := {0, Infinity};

sequencePatternLengthRange[(Verbatim[PatternSequence] | Verbatim[OrderlessPatternSequence])[ps___]] :=
  Total[Append[ReleaseHold @ Map[sequencePatternLengthRange, Hold[{ps}], {2}], {0, 0}]];

sequencePatternLengthRange[_Verbatim] := {1, 1};

sequencePatternLengthRange[Verbatim[HoldPattern][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[HoldPattern][___]] := {Infinity, 0};

(* Literal is an obsolete name of HoldPattern that is not in the guide, but still works. *)
sequencePatternLengthRange[Verbatim[Literal][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Literal][___]] := {Infinity, 0};

(* IgnoringInactive[p] matches a single element alone in a list, but what p matches after another element or in
   Alternatives. *)
sequencePatternLengthRange[Verbatim[IgnoringInactive][p_]] := MinMax[{{1, 1}, sequencePatternLengthRange[p]}];
sequencePatternLengthRange[Verbatim[IgnoringInactive][___]] := {Infinity, 0};

sequencePatternLengthRange[_KeyValuePattern] := {1, 1};

sequencePatternLengthRange[Verbatim[Condition][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Condition][___]] := {Infinity, 0};

sequencePatternLengthRange[Verbatim[PatternTest][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[PatternTest][___]] := {Infinity, 0};

sequencePatternLengthRange[Verbatim[Optional][p_, _]] := {0, Max @ sequencePatternLengthRange[p]};
(* Optional[p] without a default value, such as x_., matches a single element directly in a rule input, because List is
   Locked and has no Default. Inside other constructs, such as Alternatives or Repeated, it can also match nothing or
   what p matches. *)
sequencePatternLengthRange[Verbatim[Optional][p_]] := {0, Max[1, Max @ sequencePatternLengthRange[p]]};
sequencePatternLengthRange[Verbatim[Optional][___]] := {Infinity, 0};

(* Documented pattern constructs are compound expressions with System` heads other than List. So lists, atoms, and
   expressions with other heads, such as v[x_], match exactly one expression in any WL version. This keeps most rules
   fast on WL versions that the definitions above have not been checked against yet. *)
sequencePatternLengthRange[_List] := {1, 1};
sequencePatternLengthRange[p_] /; AtomQ[Unevaluated[p]] := {1, 1};
sequencePatternLengthRange[h_[___]] /; !MatchQ[Unevaluated[h], _Symbol] || Context[h] =!= "System`" := {1, 1};

(* What remains are System` expressions, such as DirectedEdge[a_, b_], a_ -> b_ or x_ + y_. They are not pattern
   constructs on the WL versions that the definitions above have been checked against, the last of which is WL 15.0.
   For a new WL version, raise the version below and run the tests. The "Multiset System Pattern Constructs" test in
   Tests/MultisetSubstitutionSystem.wlt then reports new pattern constructs and argument forms that change the number
   of matched elements. Also skim the release notes and the Patterns guide
   (https://reference.wolfram.com/language/guide/Patterns.html) for changes that the test might not exercise. Until
   the version is raised, the tests for System` rule inputs in Tests/MultisetSubstitutionSystem.wlt fail as a
   reminder. *)
sequencePatternLengthRange[_] := If[$VersionNumber <= 15.0, {1, 1}, {0, Infinity}];
