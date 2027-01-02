Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["AtomicStateSystem"]

SetUsage @ "
AtomicStateSystem[{pattern$1 :> output$1, pattern$2 :> output$2, $$}] is a rewriting system that matches pattern$i to \
entire states and replaces them with output$i.
AtomicStateSystem should be used as the first argument in functions such as GenerateMultihistory.
";

SyntaxInformation[AtomicStateSystem] = {"ArgumentsPattern" -> {rules_}};

declareSystem[AtomicStateSystem, generateAtomicStateSystem, _, {MaxGeneration, MaxDestroyerEvents, MaxEvents}, True];

generateAtomicStateSystem[AtomicStateSystem[rawRules___], init_, parameters_] := ModuleScope[
  rules = parseRules[rawRules];
  Multihistory[
    SetReplaceType[AtomicStateSystem, 0],
    <|"Rules" -> rules,
      "TokenEventMultihistory" -> evolveSetSubstitutionSystem[
        (* Every state is a single token. There are no other ones to match it with, so it's enough to evaluate the rules
           for each of them. *)
        ConstantArray[HoldComplete[{_}], Length[rules]], instantiate[rules], {init}, parameters]|>]
];

instantiate[rules_][ruleIndex_, {state_}] := ModuleScope[
  rule = rules[[ruleIndex]];
  List /@ Check[
    ReplaceList[state, rule], throw[Failure["ruleInstantiationMessage", <|"rule" -> rule, "inputs" -> state|>]]]
];

(* Parsing *)

$singleRulePattern = _Rule | _RuleDelayed;
parseRules[rawRules : $singleRulePattern] := {rawRules};
parseRules[rawRules : {$singleRulePattern...}] := rawRules;
declareMessage[General::invalidAtomicStateRules, "Rules `rules` must be a Rule, a RuleDelayed or a List of them."];
parseRules[rawRules_] := throw[Failure["invalidAtomicStateRules", <|"rules" -> rawRules|>]];
parseRules[rawRules___] /; !CheckArguments[AtomicStateSystem[rawRules], 1] := throw[Failure[None, <||>]];

(* Conversion to Token Event Multihistory *)

declareTypeTranslation[
  toTokenEventMultihistory, SetReplaceType[AtomicStateSystem, 0], SetReplaceType[TokenEventSystem, 0]];

toTokenEventMultihistory[multihistory_] := containedTokenEventMultihistory[multihistory];
