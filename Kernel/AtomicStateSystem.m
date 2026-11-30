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

(* The rules are evaluated by the MultisetSubstitutionSystem with their right-hand sides intact, so that conditions and
   scoping constructs there work the same way as in ReplaceList. Each output is wrapped in a List afterwards. *)

generateAtomicStateSystem[AtomicStateSystem[rules___], init_, parameters_] := ModuleScope[
  toAtomicStateMultihistory[rules] @ generateMultisetSubstitutionSystem[
    MultisetSubstitutionSystem[toMultisetRules[rules]],
    {init},
    Join[parameters, <|MinEventInputs -> 1, MaxEventInputs -> 1|>],
    List]
];

(* Parsing *)

$singleRulePattern = _Rule | _RuleDelayed;
toMultisetRules[atomicRules : $singleRulePattern] := toMultisetRules @ {atomicRules};
toMultisetRules[atomicRules : {$singleRulePattern...}] := MapAt[List, #, {1}] & /@ atomicRules;
declareMessage[General::invalidAtomicStateRules, "Rules `rules` must be a Rule, a RuleDelayed or a List of them."];
toMultisetRules[atomicRules_] := throw[Failure["invalidAtomicStateRules", <|"rules" -> atomicRules|>]];
toMultisetRules[atomicRules___] /; !CheckArguments[AtomicStateSystem[atomicRules], 1] := throw[Failure[None, <||>]];

(* Conversion to Atomic State Multihistory *)
(* Not done as a normal translation because it should fail if rules have multiple inputs/outputs. *)
(* Version 1 contains a MultisetSubstitutionSystem Multihistory of version 1 with intact right-hand sides of rules and
   List as the "OutputFunction". Version 0 contained one of version 0 with List applied to both sides of each rule. *)

toAtomicStateMultihistory[rules_][multisetMultihistory_] := Multihistory[
  SetReplaceType[AtomicStateSystem, 1], <|"Rules" -> rules, "MultisetMultihistory" -> multisetMultihistory|>];

(* Conversion to Multiset Multihistory *)

declareTypeTranslation[
  toMultisetMultihistory, SetReplaceType[AtomicStateSystem, 1], SetReplaceType[MultisetSubstitutionSystem, 1]];

toMultisetMultihistory[Multihistory[_, data_]] := data["MultisetMultihistory"];

(* A separate function is used for version 0 so that $SetReplaceTypeGraph does not show a path from version 0 to
   MultisetSubstitutionSystem version 1 that skips the migration. *)

declareTypeTranslation[toMultisetMultihistoryVersion0,
                       SetReplaceType[AtomicStateSystem, 0],
                       SetReplaceType[MultisetSubstitutionSystem, 0]];

toMultisetMultihistoryVersion0[Multihistory[_, data_]] := data["MultisetMultihistory"];

(* Conversion to WolframModelEvolutionObject *)
(* Not done through MultisetSubstitutionSystem because the rules of the latter are not valid MultisetSubstitutionSystem
   rules on their own (they need the "OutputFunction"). The original rules are used instead. *)

declareTypeTranslation[
  toWolframModelEvolutionObject, SetReplaceType[AtomicStateSystem, 1], SetReplaceType[WolframModelEvolutionObject, 2]];

toWolframModelEvolutionObject[Multihistory[_, data_]] :=
  multisetDataToWolframModelEvolutionObject[Last @ data["MultisetMultihistory"], data["Rules"]];
