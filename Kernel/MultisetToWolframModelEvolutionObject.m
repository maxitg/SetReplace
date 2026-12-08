Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

declareTypeTranslation[toWolframModelEvolutionObject,
                       SetReplaceType[MultisetSubstitutionSystem, 0],
                       SetReplaceType[WolframModelEvolutionObject, 2]];

toWolframModelEvolutionObject[Multihistory[_, data_]] := (
  Scan[checkNotMissing, Lookup[data, {"Expressions", "EventInputs", "EventOutputs"}]];
  (* WolframModelEvolutionObject requires every token to have a single creator event. *)
  If[!unfoldedMultisetHistoryQ[data], throw[Failure["foldedMultisetMultihistory", <||>]]];
  WolframModelEvolutionObject[<|
    "Version" -> 2,
    "Rules" -> Normal @ checkNotMissing[data["Rules"]],
    "MaxCompleteGeneration" -> Missing[],
    "TerminationReason" -> Switch[data["TerminationReason"],
      "Complete", "FixedPoint",
      "MaxEvents", "MaxEvents",
      _, throw[Failure["corruptMultisetMultihistory", <||>]]],
    "AtomLists" -> Normal @ checkNotMissing[data["Expressions"]],
    "EventRuleIDs" -> Normal @ checkNotMissing[data["EventRuleIndices"]],
    "EventInputs" -> Normal @ checkNotMissing[data["EventInputs"]],
    "EventOutputs" -> Normal @ checkNotMissing[data["EventOutputs"]],
    "EventGenerations" -> Normal @ checkNotMissing[data["EventGenerations"]]
  |>]
);

declareMessage[
  General::corruptMultisetMultihistory,
  "MultisetSubstitutionSystem Multihistory is corrupt in `expr`. Use MultisetSubstitutionSystem and a generator " <>
  "function such as GenerateMultihistory to generate MultisetSubstitutionSystem Multihistory objects."];

declareMessage[
  General::foldedMultisetMultihistory,
  "MultisetSubstitutionSystem Multihistory in `expr` has deduplicated tokens, which WolframModelEvolutionObject " <>
  "does not support. Use Unfold to duplicate them."];

checkNotMissing[_ ? MissingQ] := throw[Failure["corruptMultisetMultihistory", <||>]];
checkNotMissing[arg_] := arg;
