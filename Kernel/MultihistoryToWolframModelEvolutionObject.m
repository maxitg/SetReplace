Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

declareTypeTranslation[multisetToWolframModelEvolutionObject,
                       SetReplaceType[MultisetSubstitutionSystem, 0],
                       SetReplaceType[WolframModelEvolutionObject, 2]];

multisetToWolframModelEvolutionObject[multihistory_] := toWolframModelEvolutionObject[multihistory];

declareTypeTranslation[hypergraphToWolframModelEvolutionObject,
                       SetReplaceType[HypergraphSubstitutionSystem, 0],
                       SetReplaceType[WolframModelEvolutionObject, 2]];

hypergraphToWolframModelEvolutionObject[multihistory_] := toWolframModelEvolutionObject[multihistory];

declareTypeTranslation[atomicStateToWolframModelEvolutionObject,
                       SetReplaceType[AtomicStateSystem, 0],
                       SetReplaceType[WolframModelEvolutionObject, 2]];

atomicStateToWolframModelEvolutionObject[multihistory_] := toWolframModelEvolutionObject[multihistory];

(* Works for all systems that have rules supported by WolframModel, and contain a TokenEventSystem Multihistory. *)

toWolframModelEvolutionObject[multihistory : Multihistory[_, KeyValuePattern["Rules" -> rules_]]] := With[{
    data = Last @ containedTokenEventMultihistory[multihistory]},
  WolframModelEvolutionObject[<|
    "Version" -> 2,
    "Rules" -> rules,
    "MaxCompleteGeneration" -> Missing[],
    "TerminationReason" -> Replace[data["TerminationReason"], "Complete" -> "FixedPoint"],
    "AtomLists" -> data["Tokens"],
    "EventRuleIDs" -> data["EventRuleIndices"],
    "EventInputs" -> data["EventInputs"],
    "EventOutputs" -> data["EventOutputs"],
    "EventGenerations" -> data["EventGenerations"]
  |>]
];

toWolframModelEvolutionObject[_] := throw[Failure["corruptMultihistory", <||>]];
