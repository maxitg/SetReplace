Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["MultisetSubstitutionSystem"]

(* Package scope for tests; a public property is proposed in #772. *)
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

declareMessage[
  General::ruleInputLongestShortest,
  "The input of the rule `rule` contains `pattern`. Longest and Shortest are not supported in rule inputs, because " <>
  "MultisetSubstitutionSystem chooses its own event order."];

declareMessage[
  General::ruleInputCountUnknown,
  "Could not determine how many tokens the rule `rule` takes, so it will be tried with any number of tokens. " <>
  "This is a weed in SetReplace; please report it."];

multisetRuleInputCountRange[rule_] := ModuleScope[
  (* Reject Longest and Shortest: they promise which matches come first, but the system chooses its own event order.
     It takes the smallest token tuples first, and creates the events of one tuple in ReplaceList order. A parameter to
     control the order is planned. Inside ordinary expressions, such as f[Longest[x__], y__], they only affect how one
     token matches, so they are allowed there. *)
  orderPatterns = Cases[inputSubpatterns[rule], HoldComplete[p : (_Longest | _Shortest)] :> HoldForm[p]];
  If[orderPatterns =!= {},
    throw[Failure["ruleInputLongestShortest", <|"rule" -> rule, "pattern" -> First[orderPatterns]|>]]
  ];
  range = inputCountRange[rule];
  (* Handle invalid ranges, so that evolution still works before the weed is fixed. *)
  If[MatchQ[range, {Repeated[_Integer ? NonNegative | Infinity, {2}]}],
    range
  ,
    message[MultisetSubstitutionSystem::ruleInputCountUnknown, <|"rule" -> rule|>];
    {0, Infinity}
  ]
];

(* Subpatterns that match the token list or sequences of tokens: found through pattern constructs and the lists of the
   rule input, but not inside ordinary expressions like f[...], which match one token. *)
Attributes[inputSubpatterns] = Attributes[sequenceSubpatterns] = {HoldAllComplete};
With[{construct = Verbatim[Pattern] | Verbatim[Alternatives] | Verbatim[Repeated] | Verbatim[RepeatedNull] |
      Verbatim[Longest] | Verbatim[Shortest] | Verbatim[PatternSequence] | Verbatim[OrderlessPatternSequence] |
      Verbatim[HoldPattern] | Verbatim[Literal] | Verbatim[Condition] | Verbatim[PatternTest] | Verbatim[Optional] |
      Verbatim[IgnoringInactive]},
  inputSubpatterns[(input_ :> _) | (input_ -> _)] := inputSubpatterns[input];
  inputSubpatterns[input_List] := Join @@ ReleaseHold @ Map[sequenceSubpatterns, Hold[input], {2}];
  inputSubpatterns[Verbatim[Except][_, input_]] := inputSubpatterns[input];
  inputSubpatterns[p : construct[args___]] :=
    Prepend[Join @@ (inputSubpatterns /@ HoldComplete[args]), HoldComplete[p]];
  inputSubpatterns[_] := {};
  sequenceSubpatterns[p : construct[args___]] :=
    Prepend[Join @@ (sequenceSubpatterns /@ HoldComplete[args]), HoldComplete[p]];
  sequenceSubpatterns[p_] := {HoldComplete[p]};
];

inputCountRange[(input_ :> _) | (input_ -> _)] := inputCountRange[input];
inputCountRange[Verbatim[HoldPattern][input_List]] :=
  Total[Append[ReleaseHold @ Map[sequencePatternLengthRange, Hold[input], {2}], {0, 0}]];
inputCountRange[Verbatim[Literal][input_List]] := inputCountRange[HoldPattern[input]];
inputCountRange[input_List] := inputCountRange[HoldPattern[input]];
inputCountRange[Verbatim[Alternatives][patterns__]] := MinMax[inputCountRange /@ {patterns}];
inputCountRange[(Verbatim[Condition] | Verbatim[PatternTest])[input_, _]] := inputCountRange[input];
inputCountRange[Verbatim[Pattern][_, obj_]] := inputCountRange[obj];
inputCountRange[Verbatim[Except][_, p_]] := inputCountRange[p];
inputCountRange[Verbatim[Verbatim][p_List]] := ConstantArray[Length[p], 2];
inputCountRange[_] := {0, Infinity};

(* Hold patterns completely, because they can come from inside HoldPattern and must not be evaluated. *)

Attributes[sequencePatternLengthRange] := {HoldAllComplete};

(* A held Sequence is valid, but never matches, because tokens are elements of evaluated lists. *)
sequencePatternLengthRange[_Sequence] := {Infinity, 0};

(* Enumerate the pattern constructs from https://reference.wolfram.com/language/guide/Patterns.html, except Longest and
   Shortest, which multisetRuleInputCountRange rejects. Constructs with invalid syntax get {0, Infinity}: a future WL
   version could make them valid, and this way the matcher sees them and its message reaches the user. *)

sequencePatternLengthRange[Verbatim[Pattern][_, obj_]] := sequencePatternLengthRange[obj];
sequencePatternLengthRange[Verbatim[Pattern][___]] := {0, Infinity};

sequencePatternLengthRange[_Blank] := {1, 1};
sequencePatternLengthRange[_BlankSequence] := {1, Infinity};
sequencePatternLengthRange[_BlankNullSequence] := {0, Infinity};
(* Treat any Except in Alternatives as unknown, to work around a matcher weed: there, Except can match any number of
   tokens. *)
sequencePatternLengthRange[a : Verbatim[Alternatives][p__]] :=
  If[MemberQ[sequenceSubpatterns[a], HoldComplete[_Except]],
    {0, Infinity}
  ,
    MinMax[ReleaseHold @ Map[sequencePatternLengthRange, Hold[{p}], {2}]]
  ];
sequencePatternLengthRange[Verbatim[Alternatives][]] := {Infinity, 0}; (* valid, but matches nothing *)

zeroPreferenceProduct[0, _] := 0;
zeroPreferenceProduct[_, 0] := 0;
zeroPreferenceProduct[a_, b_] := a * b;
zeroPreferenceProduct[{a_, b_}, {c_, d_}] := {zeroPreferenceProduct[a, c], zeroPreferenceProduct[b, d]};

(* Valid counts. Like the matcher, these do not evaluate counts, so 1 + 1 is not a count, but the symbol Infinity is. *)
Attributes[repeatCountQ] = Attributes[maxRepeatCountQ] = {HoldAllComplete};
repeatCountQ[n_] := MatchQ[Unevaluated[n], _Integer ? NonNegative];
maxRepeatCountQ[n_] := repeatCountQ[n] || MatchQ[Unevaluated[n], HoldPattern[Infinity] | DirectedInfinity[1]];

(* Treat repeated defaults as unknown, to work around a matcher weed: it can then use fewer or more repetitions than
   the count. *)
sequencePatternLengthRange[r : (_Repeated | _RepeatedNull)] :=
  If[FreeQ[HoldComplete[r], _Optional], repetitionLengthRange[r], {0, Infinity}];

Attributes[repetitionLengthRange] = {HoldAllComplete};
repetitionLengthRange[Verbatim[Repeated][p_]] := {Min @ sequencePatternLengthRange[p], Infinity};
repetitionLengthRange[Verbatim[RepeatedNull][_]] := {0, Infinity};
(* Treat a maximum count of 0 as 1, to work around a matcher weed: next to x_., RepeatedNull[f[__], 0] matches one
   f[...], so {RepeatedNull[f[__], 0], x_.} matches {f[1], 2}. *)
repetitionLengthRange[Verbatim[Repeated][p_, {0} | {0, 0}]] := {0, Max @ sequencePatternLengthRange[p]};
repetitionLengthRange[Verbatim[RepeatedNull][p_, 0 | {0} | {0, 0}]] := {0, Max @ sequencePatternLengthRange[p]};
(* Only valid counts, so that a list never reaches the max_ definitions, whatever the order. Invalid counts fall
   through to the last definitions. *)
repetitionLengthRange[Verbatim[Repeated][p_, {min_, max_}]] /;
    repeatCountQ[min] && maxRepeatCountQ[max] && min <= max :=
  zeroPreferenceProduct[{min, max}, sequencePatternLengthRange[p]];
repetitionLengthRange[Verbatim[RepeatedNull][p_, {min_, max_}]] /;
    repeatCountQ[min] && maxRepeatCountQ[max] && min <= max :=
  zeroPreferenceProduct[{min, max}, sequencePatternLengthRange[p]];
repetitionLengthRange[Verbatim[Repeated][p_, {n_}]] /; repeatCountQ[n] :=
  zeroPreferenceProduct[{n, n}, sequencePatternLengthRange[p]];
repetitionLengthRange[Verbatim[RepeatedNull][p_, {n_}]] /; repeatCountQ[n] :=
  zeroPreferenceProduct[{n, n}, sequencePatternLengthRange[p]];
repetitionLengthRange[Verbatim[Repeated][p_, max_]] /; maxRepeatCountQ[max] :=
  zeroPreferenceProduct[{1, max}, sequencePatternLengthRange[p]];
repetitionLengthRange[Verbatim[RepeatedNull][p_, max_]] /; maxRepeatCountQ[max] :=
  {0, zeroPreferenceProduct[max, Max @ sequencePatternLengthRange[p]]};
repetitionLengthRange[Verbatim[Repeated][___]] := {0, Infinity};
repetitionLengthRange[Verbatim[RepeatedNull][___]] := {0, Infinity};

(* Variable-length sequences are not allowed as a second argument to Except. *)
sequencePatternLengthRange[_Except] := {1, 1};

sequencePatternLengthRange[_OptionsPattern] := {0, Infinity};

sequencePatternLengthRange[(Verbatim[PatternSequence] | Verbatim[OrderlessPatternSequence])[ps___]] :=
  Total[Append[ReleaseHold @ Map[sequencePatternLengthRange, Hold[{ps}], {2}], {0, 0}]];

sequencePatternLengthRange[_Verbatim] := {1, 1};

sequencePatternLengthRange[Verbatim[HoldPattern][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[HoldPattern][___]] := {0, Infinity};

(* Literal is an obsolete HoldPattern that still works. *)
sequencePatternLengthRange[Verbatim[Literal][p_]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Literal][___]] := {0, Infinity};

(* Widen IgnoringInactive[p] to include 1, to work around a matcher weed: alone it takes one element, but after another
   IgnoringInactive or in Alternatives it takes what p takes. *)
sequencePatternLengthRange[Verbatim[IgnoringInactive][p_]] := MinMax[{{1, 1}, sequencePatternLengthRange[p]}];
sequencePatternLengthRange[Verbatim[IgnoringInactive][___]] := {0, Infinity};

sequencePatternLengthRange[_KeyValuePattern] := {1, 1};

sequencePatternLengthRange[Verbatim[Condition][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[Condition][___]] := {0, Infinity};

sequencePatternLengthRange[Verbatim[PatternTest][p_, _]] := sequencePatternLengthRange[p];
sequencePatternLengthRange[Verbatim[PatternTest][___]] := {0, Infinity};

sequencePatternLengthRange[Verbatim[Optional][p_, _]] := {0, Max @ sequencePatternLengthRange[p]};
(* Widen x_., to work around a matcher weed: directly in a rule input it takes one element, since List has no Default,
   but inside Alternatives or Repeated it can take none, or what p takes. *)
sequencePatternLengthRange[Verbatim[Optional][p_]] := {0, Max[1, Max @ sequencePatternLengthRange[p]]};
sequencePatternLengthRange[Verbatim[Optional][___]] := {0, Infinity};

(* Lists, atoms and non-System` expressions are never pattern constructs, so they take one element on any WL version.
   This keeps most rules fast on versions newer than the gate below. *)
sequencePatternLengthRange[_List] := {1, 1};
sequencePatternLengthRange[p_] /; AtomQ[Unevaluated[p]] := {1, 1};
sequencePatternLengthRange[h_[___]] /; !MatchQ[Unevaluated[h], _Symbol] || Context[h] =!= "System`" := {1, 1};

(* Other System` expressions, such as DirectedEdge[a_, b_], take one element on the WL versions checked so far, but a
   newer version could add pattern constructs.
   For a new WL version, raise the version below and run the tests: the "Multiset System Pattern Constructs" test
   reports new pattern constructs and argument forms. Also skim the release notes and the Patterns guide for changes
   that the test might miss. Until then, the tests for System` rule inputs fail as a reminder. *)
sequencePatternLengthRange[_] := If[$VersionNumber <= 15.0, {1, 1}, {0, Infinity}];
