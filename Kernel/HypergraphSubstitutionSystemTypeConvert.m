Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

(* MultisetSubstitutionSystem *)

(* Properties that only use tokens and events, such as TokenEventGraph, are implemented for multiset multihistories. *)

declareTypeTranslation[
  toMultisetMultihistory,
  SetReplaceType[HypergraphSubstitutionSystem, 0],
  SetReplaceType[MultisetSubstitutionSystem, 0]];

toMultisetMultihistory[Multihistory[_, data_]] := Multihistory[
  SetReplaceType[MultisetSubstitutionSystem, 0],
  Join[
    <|"Rules" -> toPatternRules[data["Rules"], HypergraphSubstitutionSystem]|>,
    KeyTake[data, {"TerminationReason", "Expressions", "EventRuleIndices", "EventInputs", "EventOutputs",
                   "EventGenerations"}]]];

(* WolframModelEvolutionObject *)

declareTypeTranslation[
  toWolframModelEvolutionObject,
  SetReplaceType[HypergraphSubstitutionSystem, 0],
  SetReplaceType[WolframModelEvolutionObject, 2]];

declareMessage[
  General::foldedHypergraphMultihistory,
  "HypergraphSubstitutionSystem Multihistory in `expr` has deduplicated tokens, which WolframModelEvolutionObject " <>
  "does not support. Use Unfold to duplicate them."];

toWolframModelEvolutionObject[Multihistory[_, data_]] := (
  (* WolframModelEvolutionObject requires every token to have a single creator event. *)
  If[!unfoldedMultisetHistoryQ[data], throw[Failure["foldedHypergraphMultihistory", <||>]]];
  WolframModelEvolutionObject[<|
    "Version" -> 2,
    "Rules" -> data["Rules"],
    "MaxCompleteGeneration" -> Missing[],
    "TerminationReason" -> Replace[data["TerminationReason"], "Complete" -> "FixedPoint"],
    "AtomLists" -> Normal @ data["Expressions"],
    "EventRuleIDs" -> Normal @ data["EventRuleIndices"],
    "EventInputs" -> Normal @ data["EventInputs"],
    "EventOutputs" -> Normal @ data["EventOutputs"],
    "EventGenerations" -> Normal @ data["EventGenerations"]
  |>]
);
