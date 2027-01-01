Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["TokenEventSystem"]

PackageScope["tokenEventMultihistory"]
PackageScope["containedTokenEventMultihistory"]

SetUsage @ "
TokenEventSystem is the type of Multihistory objects that only contain tokens and events, regardless of the system \
that created them.
* SetReplaceTypeConvert[TokenEventSystem] converts Multihistory objects of other systems to this type.
";

SyntaxInformation[TokenEventSystem] = {"ArgumentsPattern" -> {}};

(* Other systems contain this object in addition to anything that is specific to them, such as rules. This way,
   properties that only need tokens and events can be implemented once for all systems.

   "Tokens" are the contents of tokens. Everything else refers to tokens by their indices in this list. There is one
   element for each event in "EventRuleIndices", "EventInputs", "EventOutputs" and "EventGenerations". The first event
   is the initial one, which creates the initial state. Its rule index and generation are 0, and it has no inputs.

   "TerminationReason" is "Complete" if there are no more events that satisfy the event-selection parameters, such as
   MaxGeneration. Otherwise, it is the name of the stopping-condition parameter that was reached, such as "MaxEvents".

   Tokens and events are in ordinary lists, so that they can be shared between objects, compared and saved. *)

tokenEventMultihistory[data_Association] := Multihistory[SetReplaceType[TokenEventSystem, 0], data];

(* Other systems should have this object in their "TokenEventMultihistory" key. The function checks that everything is
   there, so that damaged objects do not silently give wrong results. *)

containedTokenEventMultihistory[Multihistory[_, KeyValuePattern[
    "TokenEventMultihistory" -> multihistory : Multihistory[
      SetReplaceType[TokenEventSystem, 0],
      KeyValuePattern[{
        "TerminationReason" -> _String,
        "Tokens" -> _List,
        "EventRuleIndices" -> _List,
        "EventInputs" -> _List,
        "EventOutputs" -> _List,
        "EventGenerations" -> _List}] ? AssociationQ]]]] := multihistory;

declareMessage[
  General::corruptMultihistory,
  "Multihistory in `expr` is corrupt. Use a generator function such as GenerateMultihistory to create Multihistory " <>
  "objects."];
containedTokenEventMultihistory[_] := throw[Failure["corruptMultihistory", <||>]];
