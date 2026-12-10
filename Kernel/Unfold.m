Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["Unfold"]

PackageScope["unfoldingLists"]
PackageScope["checkGeneration"]

SetUsage @ "
Unfold[multihistory$] yields a multihistory in which every token is created by exactly one event by duplicating the \
deduplicated tokens of multihistory$.
Unfold[multihistory$, generation$] only creates tokens up to generation$.
* Tokens of the result are instances of the tokens of multihistory$ and have the same contents, up to the names of \
vertices for HypergraphSubstitutionSystem.
* An instance of an event is created for every sequence of spacelike-separated instances of its inputs.
* Only the tokens and events of multihistory$ are used for that, not its rules.
* For MultisetSubstitutionSystem, Unfold[multihistory$] does not terminate if multihistory$ has loops that can be \
traversed indefinitely, and there are no options.
* For HypergraphSubstitutionSystem, tokens are created up to the generation of multihistory$ by default. generation$ \
can only be larger if AllGenerationsQ[multihistory$] is True, because deduplications are only checked up to the \
generation of multihistory$.
* For HypergraphSubstitutionSystem, the vertices are also renamed, so that different instances of an event create \
different vertices, as in GenerateMultihistory. A new vertex can have the name of a vertex of the inputs of its event \
in multihistory$, so which vertices of the outputs are new is read from the rules: the vertices of the outputs of a \
rule that are not in its inputs. The rules are not matched or evaluated.
* With \"UniqueVertices\" -> False, vertices keep their names, and the rules are only used by the check of a larger \
generation$. The same name can then stand for different vertices in tokens that are never in the same state.
* Tokens and events are created in the same order as in GenerateMultihistory.
";

Options[Unfold] = {"UniqueVertices" -> True};

SyntaxInformation[Unfold] = {
  "ArgumentsPattern" -> {multihistoryOrGeneration_., generation_., OptionsPattern[]},
  "OptionNames" -> Options[Unfold][[All, 1]]};

declareRawProperty[unfold, SetReplaceType[MultisetSubstitutionSystem, 0], Unfold];

declareMessage[
  General::invalidGeneration, "Generation `generation` in `expr` should be a non-negative number or Infinity."];

unfold[][object_] := unfold[Infinity][object];

unfold[maxGeneration : Except[_Rule | _RuleDelayed]][Multihistory[_, data_]] := ModuleScope[
  checkGeneration[maxGeneration];
  (* Events are created in the same order as in generateMultisetSubstitutionSystem: by the sorted inputs with fewer
     inputs first, then by the inputs, then by the rule, and then by the instantiation, which has the order of the
     folded events. *)
  unfolding = unfoldingLists[data, maxGeneration, {Length[#1], Sort[#1], #1, #2} &];
  multisetHistory[
    data["Rules"],
    data["TerminationReason"],
    Normal[data["Expressions"]][[unfolding["TokenFoldedTokens"]]],
    Normal[data["EventRuleIndices"]][[unfolding["EventFoldedEvents"]]],
    unfolding["EventInputs"],
    unfolding["EventOutputs"],
    unfolding["EventGenerations"]]
];

declareMessage[Unfold::unexpectedArguments,
               "Only Multihistory, an optional generation and, for HypergraphSubstitutionSystem, options are " <>
               "expected as Unfold arguments in `expr`."];
unfold[___][_] := throw[Failure["unexpectedArguments", <||>]];

checkGeneration[_ ? (GreaterEqualThan[0])] := Null;
checkGeneration[generation_] := throw[Failure["invalidGeneration", <|"generation" -> generation|>]];

(* Unfolds the tokens and events of a history, which is the same for all systems with the layout of multisetHistory.
   eventOrder[inputs, ruleIndex] is the value by which the generator of the system orders its events. *)

unfoldingLists[data_, maxGeneration_, eventOrder_] := ModuleScope[
  foldedRuleIndices = Normal @ data["EventRuleIndices"];
  foldedInputs = Normal @ data["EventInputs"];
  foldedOutputs = Normal @ data["EventOutputs"];
  (* foldedToken -> {{foldedEvent, inputPosition}, ...} *)
  foldedDestroyers = Lookup[
    GroupBy[Catenate[MapIndexed[#1 -> #2 &, foldedInputs, {2}]], First -> Last],
    Range @ data["Expressions"]["Length"],
    {}];

  tokenFoldedTokens = CreateDataStructure["DynamicArray"];
  tokenCreatorEvents = CreateDataStructure["DynamicArray"];
  eventFoldedEvents = CreateDataStructure["DynamicArray"];
  eventInputs = CreateDataStructure["DynamicArray"];
  eventOutputs = CreateDataStructure["DynamicArray"];
  eventGenerations = CreateDataStructure["DynamicArray"];
  (* destroyerChoices[event][token] -> event, the same as in generateMultisetSubstitutionSystem. *)
  destroyerChoices = CreateDataStructure["DynamicArray"];
  (* foldedToken -> {token, ...}, only has the tokens that can be used as inputs. *)
  instances = ConstantArray[{}, data["Expressions"]["Length"]];
  possibleEvents = CreateDataStructure["PriorityQueue"];

  (* Events with the same order are instantiations of the same match, which have the order of the folded events. The
     values are negated because the queue yields the largest one first. *)
  addPossibleEvent = Function[{foldedEvent, inputs},
    possibleEvents["Push", -{eventOrder[inputs, foldedRuleIndices[[foldedEvent]]], inputs, foldedEvent}]];

  spacelikeQ = Function[{token1, token2}, With[{
      choices1 = destroyerChoices["Part", tokenCreatorEvents["Part", token1]],
      choices2 = destroyerChoices["Part", tokenCreatorEvents["Part", token2]]},
    token1 =!= token2 && !KeyExistsQ[choices1, token2] && !KeyExistsQ[choices2, token1] &&
      With[{commonChoices = KeyTake[choices1, Keys[choices2]]},
        commonChoices === KeyTake[choices2, Keys[commonChoices]]]
  ]];

  (* Only finds the events for which the token is the newest input, as the other inputs need to be in instances. *)
  addInstance = Function[{token}, With[{foldedToken = tokenFoldedTokens["Part", token]},
    instances[[foldedToken]] = Append[instances[[foldedToken]], token];
    Function[{foldedEvent, inputPosition},
      addPossibleEvent[foldedEvent, #] & /@ spacelikeSequences[spacelikeQ][
        ReplacePart[instances[[foldedInputs[[foldedEvent]]]], inputPosition -> {token}]]
    ] @@@ foldedDestroyers[[foldedToken]];
  ]];

  createEvent = Function[{foldedEvent, inputs}, Module[{event, generation, outputs},
    event = eventFoldedEvents["Length"] + 1;
    generation = Max[eventGenerations["Part", tokenCreatorEvents["Part", #]] & /@ inputs, -1] + 1;
    outputs = tokenFoldedTokens["Length"] + Range[Length[foldedOutputs[[foldedEvent]]]];
    eventFoldedEvents["Append", foldedEvent];
    eventInputs["Append", inputs];
    eventOutputs["Append", outputs];
    eventGenerations["Append", generation];
    (* Join shares the data of its first argument, so the choices of every event do not take separate memory. *)
    destroyerChoices["Append", Join[
      Sequence @@ ReverseSortBy[destroyerChoices["Part", tokenCreatorEvents["Part", #]] & /@ inputs, Length],
      Association[Thread[inputs -> event]]]];
    Scan[tokenFoldedTokens["Append", #] &, foldedOutputs[[foldedEvent]]];
    Scan[tokenCreatorEvents["Append", event] &, outputs];
    (* The events that use the outputs are of the next generation, and maxGeneration can be fractional. *)
    If[generation + 1 <= maxGeneration, Scan[addInstance, outputs]];
  ]];

  createEvent[1, {}];
  addPossibleEvent[#, {}] & /@ Select[Range[2, Length[foldedInputs]], foldedInputs[[#]] === {} &];
  While[!possibleEvents["EmptyQ"],
    Replace[-possibleEvents["Pop"], {_, inputs_, foldedEvent_} :> createEvent[foldedEvent, inputs]];
  ];

  <|"TokenFoldedTokens" -> Normal @ tokenFoldedTokens,
    "EventFoldedEvents" -> Normal @ eventFoldedEvents,
    "EventInputs" -> Normal @ eventInputs,
    "EventOutputs" -> Normal @ eventOutputs,
    "EventGenerations" -> Normal @ eventGenerations,
    (* The data structures they use are no longer modified. *)
    "SpacelikeQ" -> spacelikeQ,
    (* Whether an event that uses token1 happens before token2 is created. *)
    "CausalQ" -> Function[{token1, token2},
      KeyExistsQ[destroyerChoices["Part", tokenCreatorEvents["Part", token2]], token1]]|>
];

(* Yields all sequences with one token from each list in which all tokens are spacelike separated from each other. *)

spacelikeSequences[spacelikeQ_][tokenLists_] := Fold[
  Function[{sequences, tokens},
    Catenate[Function[{sequence},
      Append[sequence, #] & /@ Select[tokens, Function[{token}, AllTrue[sequence, spacelikeQ[#, token] &]]]
    ] /@ sequences]],
  {{}},
  tokenLists];
