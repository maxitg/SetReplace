Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

declareTypeTranslation[toWolframModelEvolutionObject,
                       SetReplaceType[MultisetSubstitutionSystem, 0],
                       SetReplaceType[WolframModelEvolutionObject, 2]];

toWolframModelEvolutionObject[Multihistory[_, KeyValuePattern[{
    "Rules" -> rules_,
    "TokenEventMultihistory" -> Multihistory[_, data_] ? tokenEventMultihistoryQ
  }]]] := WolframModelEvolutionObject[<|
  "Version" -> 2,
  "Rules" -> rules,
  "MaxCompleteGeneration" -> Missing[],
  "TerminationReason" -> Replace[data["TerminationReason"], "Complete" -> "FixedPoint"],
  "AtomLists" -> data["Tokens"],
  "EventRuleIDs" -> data["EventRuleIndices"],
  "EventInputs" -> data["EventInputs"],
  "EventOutputs" -> data["EventOutputs"],
  "EventGenerations" -> data["EventGenerations"]
|>];

toWolframModelEvolutionObject[_] := throw[Failure["corruptMultisetMultihistory", <||>]];
