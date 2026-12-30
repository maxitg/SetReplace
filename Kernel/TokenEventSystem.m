Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["TokenEventSystem"]

PackageScope["tokenEventMultihistory"]

SetUsage @ "
TokenEventSystem is the type of Multihistory objects that only contain tokens and events, regardless of the system \
that created them.
* SetReplaceTypeConvert[TokenEventSystem] can be used to extract it from Multihistory objects of other systems.
";

SyntaxInformation[TokenEventSystem] = {"ArgumentsPattern" -> {}};

(* Other systems contain this object in addition to anything that is specific to them, such as rules. This way,
   properties that only need tokens and events can be implemented once for all systems.

   "Tokens" are the contents of tokens. Everything else refers to tokens by their indices in this list. There is one
   element for each event in "EventRuleIndices", "EventInputs", "EventOutputs" and "EventGenerations". The first event
   is the initial one, which creates the initial state. Its rule index and generation are 0, and it has no inputs.
   "TerminationReason" is "Complete" if no more events are possible with the parameters that were used, such as
   MaxGeneration, and "MaxEvents" if there might be more of them.

   These are ordinary lists, so that they can be shared between objects, compared and saved. *)

tokenEventMultihistory[data : KeyValuePattern[{
      "TerminationReason" -> "Complete" | "MaxEvents",
      "Tokens" -> _List,
      "EventRuleIndices" -> _List,
      "EventInputs" -> _List,
      "EventOutputs" -> _List,
      "EventGenerations" -> _List}]] :=
  Multihistory[SetReplaceType[TokenEventSystem, 0], data];
