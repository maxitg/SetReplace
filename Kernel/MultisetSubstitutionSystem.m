Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["MultisetSubstitutionSystem"]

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

generateMultisetSubstitutionSystem[MultisetSubstitutionSystem[rawRules___], init_, parameters_] := ModuleScope[
  rules = parseRules[rawRules];
  Multihistory[
    SetReplaceType[MultisetSubstitutionSystem, 0],
    <|"Rules" -> rules,
      "TokenEventMultihistory" ->
        evolveSetSubstitutionSystem[Extract[#, 1, HoldComplete] & /@ rules, instantiate[rules], init, parameters]|>]
];

declareMessage[General::ruleInstantiationMessage,
               "Messages encountered while instantiating the rule `rule` for inputs `inputs`."];
declareMessage[General::ruleOutputNotList, "Rule `rule` for inputs `inputs` did not generate a List."];

instantiate[rules_][ruleIndex_, inputs_] := ModuleScope[
  rule = rules[[ruleIndex]];
  outputs = Check[
    ReplaceList[inputs, rule], throw[Failure["ruleInstantiationMessage", <|"rule" -> rule, "inputs" -> inputs|>]]];
  If[!MatchQ[outputs, {___List}], throw[Failure["ruleOutputNotList", <|"rule" -> rule, "inputs" -> inputs|>]]];
  outputs
];

(* Parsing *)

$singleRulePattern = _Rule | _RuleDelayed;
parseRules[rawRules : $singleRulePattern] := {rawRules};
parseRules[rawRules : {$singleRulePattern...}] := rawRules;
declareMessage[General::invalidMultisetRules, "Rules `rules` must be a Rule, a RuleDelayed or a List of them."];
parseRules[rawRules_] := throw[Failure["invalidMultisetRules", <|"rules" -> rawRules|>]];
parseRules[rawRules___] /; !CheckArguments[MultisetSubstitutionSystem[rawRules], 1] := throw[Failure[None, <||>]];

(* Conversion to Token Event Multihistory *)

declareTypeTranslation[
  toTokenEventMultihistory, SetReplaceType[MultisetSubstitutionSystem, 0], SetReplaceType[TokenEventSystem, 0]];

toTokenEventMultihistory[multihistory_] := containedTokenEventMultihistory[multihistory];
