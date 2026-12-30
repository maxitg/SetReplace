Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

declareTypeTranslation[toWolframModelEvolutionObject,
                       SetReplaceType[MultisetSubstitutionSystem, 0],
                       SetReplaceType[WolframModelEvolutionObject, 2]];

toWolframModelEvolutionObject[Multihistory[_, data_]] := ModuleScope[
  tokenEventData = Last @ checkNotMissing[data["TokenEventMultihistory"]];
  WolframModelEvolutionObject[<|
    "Version" -> 2,
    "Rules" -> checkNotMissing[data["Rules"]],
    "MaxCompleteGeneration" -> Missing[],
    "TerminationReason" -> Switch[tokenEventData["TerminationReason"],
      "Complete", "FixedPoint",
      "MaxEvents", "MaxEvents",
      _, throw[Failure["corruptMultisetMultihistory", <||>]]],
    "AtomLists" -> checkNotMissing[tokenEventData["Tokens"]],
    "EventRuleIDs" -> checkNotMissing[tokenEventData["EventRuleIndices"]],
    "EventInputs" -> checkNotMissing[tokenEventData["EventInputs"]],
    "EventOutputs" -> checkNotMissing[tokenEventData["EventOutputs"]],
    "EventGenerations" -> checkNotMissing[tokenEventData["EventGenerations"]]
  |>]
];

declareMessage[
  General::corruptMultisetMultihistory,
  "MultisetSubstitutionSystem Multihistory is corrupt in `expr`. Use MultisetSubstitutionSystem and a generator " <>
  "function such as GenerateMultihistory to generate MultisetSubstitutionSystem Multihistory objects."];

checkNotMissing[_ ? MissingQ] := throw[Failure["corruptMultisetMultihistory", <||>]];
checkNotMissing[arg_] := arg;
