Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["multisetDataToWolframModelEvolutionObject"]

declareTypeTranslation[toWolframModelEvolutionObject,
                       SetReplaceType[MultisetSubstitutionSystem, 1],
                       SetReplaceType[WolframModelEvolutionObject, 2]];

declareMessage[General::unrepresentableOutputFunction,
               "The rules of the multihistory in `expr` produce outputs only after applying `function` to them, " <>
               "which WolframModelEvolutionObject cannot represent."];

(* The rules alone describe the evolution only if their outputs are used as is. *)

toWolframModelEvolutionObject[Multihistory[_, data_]] := (
  If[checkNotMissing[data["OutputFunction"]] =!= Identity,
    throw[Failure["unrepresentableOutputFunction", <|"function" -> data["OutputFunction"]|>]]
  ];
  multisetDataToWolframModelEvolutionObject[data, data["Rules"]]
);

(* The rules are given separately because systems implemented on top of MultisetSubstitutionSystem (such as
   AtomicStateSystem) store their original rules elsewhere. *)

multisetDataToWolframModelEvolutionObject[data_, rules_] := WolframModelEvolutionObject[<|
  "Version" -> 2,
  "Rules" -> Normal @ checkNotMissing[rules],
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
|>];

declareMessage[
  General::corruptMultisetMultihistory,
  "MultisetSubstitutionSystem Multihistory is corrupt in `expr`. Use MultisetSubstitutionSystem and a generator " <>
  "function such as GenerateMultihistory to generate MultisetSubstitutionSystem Multihistory objects."];

checkNotMissing[_ ? MissingQ] := throw[Failure["corruptMultisetMultihistory", <||>]];
checkNotMissing[arg_] := arg;
