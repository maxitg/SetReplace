Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

declareTypeTranslation[toWolframModelEvolutionObject,
                       SetReplaceType[MultisetSubstitutionSystem, 0],
                       SetReplaceType[WolframModelEvolutionObject, 2]];

toWolframModelEvolutionObject[Multihistory[_, data_]] := WolframModelEvolutionObject[<|
  "Version" -> 2,
  "Rules" -> Normal @ checkNotMissing[data["Rules"]],
  "MaxCompleteGeneration" -> Missing[],
  "TerminationReason" -> Switch[data["TerminationReason"],
    "Complete", completeTerminationReason[data],
    "MaxEvents", "MaxEvents",
    _, throw[Failure["corruptMultisetMultihistory", <||>]]],
  "AtomLists" -> Normal @ checkNotMissing[data["Expressions"]],
  "EventRuleIDs" -> Normal @ checkNotMissing[data["EventRuleIndices"]],
  "EventInputs" -> Normal @ checkNotMissing[data["EventInputs"]],
  "EventOutputs" -> Normal @ checkNotMissing[data["EventOutputs"]],
  "EventGenerations" -> Normal @ checkNotMissing[data["EventGenerations"]]
|>];

(* MaxGeneration is an event-selection parameter, so MultisetSubstitutionSystem returns "Complete" if all remaining
   matches exceed it. WolframModel returns "MaxGenerations" in that case, and so does the conversion. Like WolframModel,
   it also returns "MaxGenerations" if a fixed point is reached exactly at MaxGeneration. Multihistories generated
   before the parameters were stored are treated as having no MaxGeneration. *)
completeTerminationReason[data_] := ModuleScope[
  maxGeneration = Lookup[Lookup[data, "Parameters", <||>], MaxGeneration, Infinity];
  If[Max[Normal @ checkNotMissing[data["EventGenerations"]]] == maxGeneration, $maxGenerationsLocal, $fixedPoint]
];

declareMessage[
  General::corruptMultisetMultihistory,
  "MultisetSubstitutionSystem Multihistory is corrupt in `expr`. Use MultisetSubstitutionSystem and a generator " <>
  "function such as GenerateMultihistory to generate MultisetSubstitutionSystem Multihistory objects."];

checkNotMissing[_ ? MissingQ] := throw[Failure["corruptMultisetMultihistory", <||>]];
checkNotMissing[arg_] := arg;
