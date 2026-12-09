Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["deduplicationAllGenerationsCheck"]

(* Checks if a token deduplication of a HypergraphSubstitutionSystem multihistory stays valid however far the
   multihistory is continued. The proof that this check is exact is in
   Research/TokenDeduplicationValidity/TokenDeduplicationValidity.md.

   data is a multihistory with deduplicated tokens that has all events up to its generation and is valid up to it.
   Continuing the multihistory, the deduplication only merges later events with the events of data if they have the
   same rule and merged inputs. All other later events and their outputs are only merged with each other, the same
   way. Different vertices that exist at the same time can then get the same name in two ways only:

   1. The name is used in data. Then both vertices are in a state that the events of data reach, so an event of data
      can create a vertex with a name that a token left in the state still uses.
   2. The name is not used in data. Then two later events are merged, create vertices, and can happen in the same
      history. The first such events only follow later events that create no vertices, so all hyperedges before them
      only have the names of data, and there are finitely many such hyperedges.

   Both are questions of whether a Petri net can reach a marking that has given tokens (covers a given marking). As
   in allGenerationsCheck, tokens of data are places, and its events are transitions. For the second question, the
   net has more places and transitions:
   - a copy of every token of data, which is made from two instances of it, so that everything made from the copies
     can be made twice in the same history;
   - a place for every hyperedge made from the copies by the matches that are not events of data and create no
     vertices, and a transition for every such match.
   The deduplication is not valid if this net covers the inputs of a match that is not an event of data and creates
   vertices.

   Coverability is decided with a backward search. It starts from the markings to cover, and replaces a marking with
   the smallest markings from which one transition covers it. The markings to cover can be covered if and only if
   the initial marking covers one of the markings found. Markings that cover a marking found before are skipped, so
   the search is finite.

   Yields <|"Valid" -> True | False | Indeterminate, "Reason" -> a string for messages if it is not True|>. "Valid" is
   Indeterminate if more than maxStateCount markings and places are needed. *)

deduplicationAllGenerationsCheck[data_, maxStateCount_] := Module[{
    rules, expressions, tokenCount, ruleIndices, inputs, outputs, newVertices, creatingRuleQ, existingMatches,
    initialMarking, transitionInputs, transitionOutputs, producers, bounds, stateCount = 0, uncoverable = <||>,
    countState, search, collisions, collision, label, matchNet, doubledTokens, net, match},
  rules = data["Rules"];
  expressions = Normal @ data["Expressions"];
  tokenCount = Length[expressions];
  {ruleIndices, inputs, outputs} = Rest @ Normal @ data[#] & /@ {"EventRuleIndices", "EventInputs", "EventOutputs"};

  (* New vertices of events, or a reason for which an event is not made by its rule in names. *)
  newVertices = MapThread[eventNewVertices[rules, expressions], {ruleIndices, inputs, outputs}];
  If[AnyTrue[newVertices, StringQ], Return[<|"Valid" -> False, "Reason" -> SelectFirst[newVertices, StringQ]|>]];

  (* Both ways need events that create vertices. *)
  creatingRuleQ = !SubsetQ[Union @@ First[#], Union @@ Last[#]] & /@ rules;
  If[NoneTrue[creatingRuleQ, TrueQ], Return[<|"Valid" -> True|>]];

  (* Markings and the inputs and outputs of transitions are associations place -> count with sorted places. *)
  initialMarking = KeySort @ Counts[First @ Normal @ data["EventOutputs"]];
  transitionInputs = KeySort @* Counts /@ inputs;
  transitionOutputs = KeySort @* Counts /@ outputs;
  producers = placeProducers[transitionOutputs];

  (* The largest numbers of instances the tokens can ever have, counting the ones that are already destroyed.
     Markings that need more are not covered, which stops the search early where data is still an unfolding. A
     transition is used at most as many times as its inputs allow, so every iteration from Infinity is an upper
     bound. *)
  bounds = ConstantArray[Infinity, tokenCount];
  Do[
    With[{newBounds = Lookup[
        Merge[
          Append[
            MapThread[
              Function[{inputCounts, outputCounts},
                With[{useBound = Min[KeyValueMap[
                    If[bounds[[#1]] === Infinity, Infinity, Quotient[bounds[[#1]], #2]] &, inputCounts]]},
                  If[useBound === 0, <||>, useBound * outputCounts]
                ]],
              {transitionInputs, transitionOutputs}],
            initialMarking],
          Total],
        Range[tokenCount],
        0]},
      If[newBounds === bounds, Break[]];
      bounds = newBounds;
    ],
    2 (tokenCount + Length[inputs])];

  countState = Function[{count},
    If[(stateCount += count) > maxStateCount,
      Throw[
        <|"Valid" -> Indeterminate,
          "Reason" -> "more than " <> ToString[maxStateCount] <> " states have to be checked"|>,
        $$result]
    ]];

  (* Backward search. Yields the first of the targets found to be covered, or None if none of them can be. If none
     can, neither can the markings found, so they are skipped in the next searches. *)
  search = Function[{targets},
    Module[{queue = CreateDataStructure["Queue"], found = <||>, add, coveredTarget},
      add = Function[{marking, target},
        Which[
          AnyTrue[Keys[marking], IntegerQ[#] && marking[#] > bounds[[#]] &] ||
              coversIndexedQ[uncoverable, marking] || coversIndexedQ[found, marking],
            Null,
          coversQ[initialMarking, marking],
            Throw[target, $$coveredTarget],
          True,
            countState[1];
            addIndexed[found, marking];
            queue["Push", {marking, target}];
        ]];
      coveredTarget = Catch[
        Scan[add[#, #] &, targets];
        While[!queue["EmptyQ"],
          Module[{marking, target},
            {marking, target} = queue["Pop"];
            Scan[
              Function[{transition},
                add[
                  KeySort @ Merge[
                    {Select[Merge[{marking, -transitionOutputs[[transition]]}, Total], Positive],
                     transitionInputs[[transition]]},
                    Total],
                  target]],
              Union @@ Lookup[producers, Keys[marking], {}]]
          ]
        ];
        None,
        $$coveredTarget];
      If[coveredTarget === None, uncoverable = Merge[{uncoverable, found}, Apply[Join]]];
      coveredTarget
    ]];

  Catch[
    (* The first way: the inputs of an event, and a token left that uses the name of a vertex the event creates. *)
    collisions = Association @ Catenate @ MapThread[
      Function[{event, inputCounts, vertices},
        KeySort[Merge[{inputCounts, <|# -> 1|>}, Total]] -> {event, #} & /@
          Select[Range[tokenCount], IntersectingQ[expressions[[#]], vertices] &]],
      {Range[Length[inputs]], transitionInputs, newVertices}];
    collision = search[Keys[collisions]];
    If[collision =!= None,
      With[{event = collisions[collision][[1]], token = collisions[collision][[2]]},
        Throw[
          <|"Valid" -> False,
            "Reason" -> "the event with inputs " <> ToString[expressions[[inputs[[event]]]]] <> " and outputs " <>
              ToString[expressions[[outputs[[event]]]]] <> " can create vertex " <>
              ToString[First[Intersection[newVertices[[event]], expressions[[token]]]]] <> " while hyperedge " <>
              ToString[expressions[[token]]] <> " with another vertex that has this name still exists"|>,
          $$result]
      ]
    ];

    (* The second way. matchNet yields {transitions as {inputs, outputs}, matches to cover as inputs -> {rule,
       places}} for the copies of the given tokens. Places are copy[token] and hyperedge[names], and a match can use
       the same place multiple times. *)
    label = Replace[{copy[token_] :> expressions[[token]], hyperedge[names_] :> names}];
    existingMatches = Association @ Thread[Transpose[{ruleIndices, inputs}] -> True];
    matchNet = Function[{copiedTokens},
      Module[{places = <||>, newPlaces = copy /@ copiedTokens, transitions = <||>, matchesToCover = <||>},
        While[newPlaces =!= {},
          countState[Length[newPlaces]];
          AssociateTo[places, # -> True & /@ newPlaces];
          newPlaces = With[{matches = newPlaceMatches[rules, label, Keys[places], newPlaces]},
            Union @@ Function[{ruleIndex, matchedPlaces, vertices},
              Which[
                (* An event of data. *)
                MatchQ[matchedPlaces, {__copy}] && KeyExistsQ[existingMatches, {ruleIndex, First /@ matchedPlaces}],
                  {},
                creatingRuleQ[[ruleIndex]],
                  matchesToCover[KeySort @ Counts[matchedPlaces]] = {ruleIndex, matchedPlaces};
                  {},
                True,
                  With[{outputPlaces = hyperedge /@ Map[vertices, Last[rules[[ruleIndex]]], {2}]},
                    transitions[{ruleIndex, matchedPlaces}] =
                      {KeySort @ Counts[matchedPlaces], KeySort @ Counts[outputPlaces]};
                    Select[outputPlaces, !KeyExistsQ[places, #] &]
                  ]
              ]
            ] @@@ matches
          ];
        ];
        {Values[transitions], matchesToCover}
      ]];

    (* Only tokens that can have two instances have copies. The search for them is only needed if the tokens that
       the bounds allow give matches to cover. *)
    doubledTokens = Select[Range[tokenCount], bounds[[#]] >= 2 &];
    net = matchNet[doubledTokens];
    If[Length[net[[2]]] > 0,
      doubledTokens = Select[doubledTokens, search[{<|# -> 2|>}] =!= None &];
      net = matchNet[doubledTokens];
    ];
    If[Length[net[[2]]] > 0,
      transitionInputs = Join[transitionInputs, <|# -> 2|> & /@ doubledTokens, net[[1, All, 1]]];
      transitionOutputs = Join[transitionOutputs, <|copy[#] -> 1|> & /@ doubledTokens, net[[1, All, 2]]];
      producers = placeProducers[transitionOutputs];
      match = search[Keys[net[[2]]]];
      If[match =!= None,
        Throw[
          <|"Valid" -> False,
            "Reason" -> "hyperedges " <> ToString[label /@ net[[2]][match][[2]]] <>
              " can exist twice at the same time and match rule " <> ToString[net[[2]][match][[1]]] <>
              " both times, and the two events are merged although the vertices they create are different"|>,
          $$result]
      ];
    ];
    <|"Valid" -> True|>,
    $$result]
];

placeProducers[transitionOutputs_] := Merge[
  Catenate @ MapIndexed[Function[{counts, index}, # -> First[index] & /@ Keys[counts]], transitionOutputs], Identity];

coversQ[marking_, counts_] := Min[Lookup[marking, Keys[counts], 0] - Values[counts]] >= 0;

(* Sets of markings are associations smallest place -> <|marking -> True, ...|>, because a marking can only cover
   the markings whose smallest places it has. *)

coversIndexedQ[markings_, marking_] := AnyTrue[
  Keys[marking],
  Function[{place}, AnyTrue[Keys[Lookup[markings, Key[place], <||>]], coversQ[marking, #] &]]];

SetAttributes[addIndexed, HoldFirst];
addIndexed[markings_, marking_] := With[{place = First[Keys[marking]]},
  If[!KeyExistsQ[markings, place], markings[place] = <||>];
  markings[[Key[place], Key[marking]]] = True;
];

(* {{rule index, places, <|rule vertex -> name, ...|>}, ...} for all matches of the rules to the places that use at
   least one of newPlaces, which are enumerated by the position of the first of newPlaces. *)

newPlaceMatches[rules_, label_, places_, newPlaces_] := With[{
    placesWithLength = GroupBy[places, Length @* label],
    newPlacesWithLength = GroupBy[newPlaces, Length @* label],
    oldPlacesWithLength = GroupBy[Complement[places, newPlaces], Length @* label]},
  Catenate @ MapIndexed[
    Function[{rule, ruleIndex},
      Catenate @ Table[
        Prepend[#, First[ruleIndex]] & /@ Fold[
          Function[{partialMatches, positionAndRuleInput},
            Catenate[
              Function[{partialMatch},
                Function[{place},
                  With[{vertices = Merge[
                      {List /@ partialMatch[[2]],
                       Merge[Thread[positionAndRuleInput[[2]] -> label[place]], DeleteDuplicates]},
                      DeleteDuplicates @* Catenate]},
                    If[AllTrue[vertices, Length[#] === 1 &],
                      {Append[partialMatch[[1]], place], First /@ vertices}
                    ,
                      Nothing
                    ]
                  ]
                ] /@ Lookup[
                  Which[
                    positionAndRuleInput[[1]] < newPosition, oldPlacesWithLength,
                    positionAndRuleInput[[1]] === newPosition, newPlacesWithLength,
                    True, placesWithLength],
                  Length[positionAndRuleInput[[2]]],
                  {}]
              ] /@ partialMatches]],
          {{{}, <||>}},
          Transpose[{Range[Length[First[rule]]], First[rule]}]],
        {newPosition, Length[First[rule]]}]],
    rules]
];
