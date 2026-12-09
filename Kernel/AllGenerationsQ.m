Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["AllGenerationsQ"]

PackageScope["allGenerationsCheck"]
PackageScope["eventNewVertices"]

SetUsage @ "
AllGenerationsQ[multihistory$] yields True if the unfolding of multihistory$ is the multihistory of its system for \
all generations, and False otherwise.
* A generated multihistory only describes all generations if no matches are left in it. A multihistory with \
deduplicated tokens can also describe infinitely many generations with loops.
* The states that the unfolding can reach are enumerated. All matches of the rules in them should be events of \
multihistory$, and different vertices that exist at the same time should have different names.
* Unfold can unfold such multihistories past their generation.
* MaxItems specifies the maximum number of states to enumerate.
";

Options[AllGenerationsQ] = Options[allGenerationsQ] = {MaxItems -> 10000};

SyntaxInformation[AllGenerationsQ] = {
  "ArgumentsPattern" -> {multihistory_., OptionsPattern[]}, "OptionNames" -> Options[AllGenerationsQ][[All, 1]]};

declareRawProperty[allGenerationsQ, SetReplaceType[HypergraphSubstitutionSystem, 0], AllGenerationsQ];

declareMessage[General::tooManyStates, "More than `count` states have to be checked in `expr`."];

allGenerationsQ[opts : OptionsPattern[]][Multihistory[_, data_]] := ModuleScope[
  checkIfKnownOptions[allGenerationsQ, {opts}];
  maxStateCount = OptionValue[allGenerationsQ, {opts}, MaxItems];
  result = allGenerationsCheck[data, maxStateCount]["Valid"];
  If[!BooleanQ[result], throw[Failure["tooManyStates", <|"count" -> maxStateCount|>]]];
  result
];

declareMessage[AllGenerationsQ::unexpectedArguments,
               "Only Multihistory and options are expected as AllGenerationsQ arguments in `expr`."];
allGenerationsQ[___][_] := throw[Failure["unexpectedArguments", <||>]];

(* The multihistory is a Petri net: tokens are places, events are transitions, and the states of single histories are
   markings (numbers of instances of every token). Its unfolding is the multihistory of the system for all generations
   if in every reachable marking:
   1. the names of vertices are in one-to-one correspondence with the vertices of the state. Then every event is made
      by its rule if it is made by its rule in names, which only depends on the event. The correspondence can only
      break if an event names a new vertex with a name that the rest of the state still uses.
   2. every match of the rules is an event.
   Both conditions stay violated if tokens are added to a marking, so it is enough to check the markings of the
   Karp-Miller coverability graph, in which the numbers of instances that can grow without bound are replaced with
   Infinity. That graph is finite.

   Yields <|"Valid" -> True | False | Indeterminate, "Reason" -> a string for messages, "InfiniteQ" -> whether the
   unfolding is infinite, if it is valid, "MissingMatch" -> {rule index, tokens}, if a match is not an event|>.
   "Valid" is Indeterminate if more than maxStateCount markings are needed. *)

allGenerationsCheck[data_, maxStateCount_] := ModuleScope[
  If[data["TerminationReason"] =!= "Complete" || data["MaxDestroyerEvents"] =!= Infinity,
    Return[<|"Valid" -> False, "Reason" -> "it is generated with MaxEvents or MaxDestroyerEvents"|>]
  ];
  rules = data["Rules"];
  expressions = Normal @ data["Expressions"];
  tokenCount = Length[expressions];
  {ruleIndices, inputs, outputs} = Rest @ Normal @ data[#] & /@ {"EventRuleIndices", "EventInputs", "EventOutputs"};
  eventCount = Length[ruleIndices];

  If[!DuplicateFreeQ[Transpose[{ruleIndices, inputs}]],
    Return[<|"Valid" -> False, "Reason" -> "it has multiple events with the same rule and inputs"|>]
  ];

  (* New vertices of events, or a reason for which an event is not made by its rule in names. *)
  newVertices = MapThread[eventNewVertices[rules, expressions], {ruleIndices, inputs, outputs}];
  If[AnyTrue[newVertices, StringQ], Return[<|"Valid" -> False, "Reason" -> SelectFirst[newVertices, StringQ]|>]];

  (* If one of these tokens is left when the event happens, two different vertices have the same name. *)
  eventClashingTokens = Function[{vertices}, Select[Range[tokenCount], IntersectingQ[expressions[[#]], vertices] &]] /@
    newVertices;

  (* {{token, count}, ...} *)
  eventInputCounts = List @@@ Normal[Counts[#]] & /@ inputs;
  eventOutputCounts = List @@@ Normal[Counts[#]] & /@ outputs;

  (* Matches that are not events, as the numbers of tokens they need. *)
  existingMatches = Association @ Thread[Transpose[{ruleIndices, inputs}] -> True];
  missingMatches = Catenate @ MapIndexed[
    Function[{rule, index},
      {First[index], #, List @@@ Normal[Counts[#]]} & /@
        Select[ruleMatches[First[rule], expressions], !KeyExistsQ[existingMatches, {First[index], #}] &]],
    rules];

  coveredQ = Function[{marking, tokenCounts}, AllTrue[tokenCounts, marking[[#[[1]]]] >= #[[2]] &]];

  (* {marking, parent} *)
  states = CreateDataStructure["DynamicArray"];
  markingStates = CreateDataStructure["HashTable"];
  stateEdges = CreateDataStructure["DynamicArray"];
  unprocessedStates = CreateDataStructure["Stack"];
  addState = Function[{marking, parent},
    states["Append", {marking, parent}];
    markingStates["Insert", marking -> states["Length"]];
    unprocessedStates["Push", states["Length"]];
  ];
  addState[Lookup[Counts[First @ Normal @ data["EventOutputs"]], Range[tokenCount], 0], 0];

  (* Depth first, so that the tokens of the last generation, which usually have matches that are not events, are
     reached before all markings of the previous generations are enumerated. *)
  result = Catch[
    While[!unprocessedStates["EmptyQ"],
      Module[{state = unprocessedStates["Pop"], marking, missingMatch},
        marking = First @ states["Part", state];
        missingMatch = SelectFirst[missingMatches, coveredQ[marking, Last[#]] &];
        If[!MissingQ[missingMatch],
          Throw[<|
            "Valid" -> False,
            "Reason" -> "hyperedges " <> ToString[expressions[[missingMatch[[2]]]]] <>
              " can exist at the same time and match rule " <> ToString[missingMatch[[1]]] <>
              ", but it has no such event",
            "MissingMatch" -> missingMatch[[{1, 2}]]|>]
        ];
        Do[
          If[coveredQ[marking, eventInputCounts[[event]]],
            Module[{nextMarking = marking, ancestor = state, ancestorMarking},
              (nextMarking[[#[[1]]]] -= #[[2]]) & /@ eventInputCounts[[event]];
              If[AnyTrue[eventClashingTokens[[event]], nextMarking[[#]] > 0 &],
                Throw[<|
                  "Valid" -> False,
                  "Reason" -> "the event with inputs " <> ToString[expressions[[inputs[[event]]]]] <> " and outputs " <>
                    ToString[expressions[[outputs[[event]]]]] <> " can create vertex " <>
                    ToString[First[newVertices[[event]]]] <> " while another vertex with this name exists"|>]
              ];
              (nextMarking[[#[[1]]]] += #[[2]]) & /@ eventOutputCounts[[event]];
              (* If a marking only adds tokens to one it is reached from, these tokens can be added any number of
                 times. *)
              While[ancestor =!= 0,
                {ancestorMarking, ancestor} = states["Part", ancestor];
                If[And @@ MapThread[LessEqual, {ancestorMarking, nextMarking}],
                  nextMarking = MapThread[If[#1 < #2, Infinity, #2] &, {ancestorMarking, nextMarking}];
                ];
              ];
              If[!markingStates["KeyExistsQ", nextMarking],
                If[states["Length"] >= maxStateCount,
                  Throw[<|
                    "Valid" -> Indeterminate,
                    "Reason" -> "more than " <> ToString[maxStateCount] <> " states have to be checked"|>]
                ];
                addState[nextMarking, state];
              ];
              stateEdges["Append", state -> markingStates["Lookup", nextMarking]];
            ]
          ],
          {event, eventCount}];
      ]
    ];
    (* The unfolding has infinitely many events if the same events can happen again and again. AcyclicGraphQ ignores
       self-loops, so they are checked separately. *)
    <|"Valid" -> True,
      "InfiniteQ" -> (
        MemberQ[Normal[states][[All, 1]], Infinity, {2}] ||
          MemberQ[Normal[stateEdges], state_ -> state_] ||
          !AcyclicGraphQ[Graph[Range[states["Length"]], DirectedEdge @@@ Normal[stateEdges]]])|>
  ];
  result
];

(* Yields the names of the vertices that the event creates, or a string with the reason for which the event is not an
   application of its rule to hyperedges with the vertices named as in the tokens. *)

eventNewVertices[rules_, expressions_][ruleIndex_, inputs_, outputs_] := ModuleScope[
  {ruleInputs, ruleOutputs} = List @@ rules[[ruleIndex]];
  description := "the event with inputs " <> ToString[expressions[[inputs]]] <> " and outputs " <>
    ToString[expressions[[outputs]]];
  If[Length /@ ruleInputs =!= Length /@ expressions[[inputs]] ||
      Length /@ ruleOutputs =!= Length /@ expressions[[outputs]],
    Return[description <> " is not made by rule " <> ToString[ruleIndex]]
  ];
  inputVertices = Merge[Thread[Catenate[ruleInputs] -> Catenate[expressions[[inputs]]]], DeleteDuplicates];
  outputVertices = Merge[Thread[Catenate[ruleOutputs] -> Catenate[expressions[[outputs]]]], DeleteDuplicates];
  newVertices = KeyDrop[outputVertices, Keys[inputVertices]];
  Which[
    !AllTrue[Join[inputVertices, outputVertices], Length[#] === 1 &] ||
        !AllTrue[Intersection[Keys[inputVertices], Keys[outputVertices]], inputVertices[#] === outputVertices[#] &],
      description <> " is not made by rule " <> ToString[ruleIndex],
    !DuplicateFreeQ[Catenate[Values[newVertices]]] ||
        IntersectingQ[Catenate[Values[newVertices]], Catenate[Values[KeyTake[inputVertices, Keys[outputVertices]]]]],
      description <> " gives the same name to different vertices of its outputs",
    True,
      Catenate[Values[newVertices]]
  ]
];

(* All sequences of tokens that the inputs of a rule match. The same token can be used multiple times, which requires
   multiple instances of it. *)

ruleMatches[ruleInputs_, expressions_] := ModuleScope[
  tokensWithLength = GroupBy[Range[Length[expressions]], Length[expressions[[#]]] &];
  (* {{tokens, <|rule vertex -> vertex, ...|>}, ...} *)
  First /@ Fold[
    Function[{partialMatches, ruleInput},
      Catenate[
        Function[{partialMatch},
          Function[{token},
            With[{vertices = Merge[
                {List /@ partialMatch[[2]], Merge[Thread[ruleInput -> expressions[[token]]], DeleteDuplicates]},
                DeleteDuplicates @* Catenate]},
              If[AllTrue[vertices, Length[#] === 1 &],
                {Append[partialMatch[[1]], token], First /@ vertices}
              ,
                Nothing
              ]
            ]
          ] /@ Lookup[tokensWithLength, Length[ruleInput], {}]
        ] /@ partialMatches]],
    {{{}, <||>}},
    ruleInputs]
];
