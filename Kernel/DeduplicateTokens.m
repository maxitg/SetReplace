Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["DeduplicateTokens"]

PackageScope["mergedHistoryLists"]

SetUsage @ "
DeduplicateTokens[multihistory$, token$1, token$2] merges token$1 and token$2 of multihistory$ into a single token.
DeduplicateTokens[multihistory$, {{token$1, token$2, $$}, $$}] merges the tokens in each of the lists.
* Tokens are specified by their indices or as MultihistoryToken[index$].
* Events that have the same rule and the same sequence of inputs after merging are merged as well, together with their \
outputs, and so on recursively.
* A merged token keeps the contents of the token with the smallest index. The remaining tokens and events are \
renumbered preserving their order.
* The result is a folded multihistory, in which a token can have multiple creator events and be its own descendant. \
Unfold yields the multihistory it corresponds to.
* For HypergraphSubstitutionSystem, vertices of the merged hyperedges are merged as well, and only valid merges are \
made: every event of the unfolding should be made by the rules, and different vertices that exist at the same time \
should stay different.
* A merge is only made if it is shown that it stays valid however far multihistory$ is continued, which is checked \
the same way as in TokenDeduplicationGraph. That usually requires multihistory$ to have more generations than the \
merged tokens.
* With \"AllGenerations\" -> False, merges that are valid up to the generation of multihistory$ are made.
* For MultisetSubstitutionSystem, the merge is not checked, and there are no options.
";

Options[DeduplicateTokens] = {"AllGenerations" -> True};

SyntaxInformation[DeduplicateTokens] = {
  "ArgumentsPattern" -> {multihistoryOrTokens_, token_., token_., OptionsPattern[]},
  "OptionNames" -> Options[DeduplicateTokens][[All, 1]]};

declareRawProperty[deduplicateTokens, SetReplaceType[MultisetSubstitutionSystem, 0], DeduplicateTokens];

deduplicateTokens[rawTokens___][Multihistory[_, data_]] := With[{merged = mergedHistoryLists[data, rawTokens]},
  multisetHistory[
    data["Rules"],
    data["TerminationReason"],
    Normal[data["Expressions"]][[merged["Tokens"]]],
    merged["EventRuleIndices"],
    merged["EventInputs"],
    merged["EventOutputs"],
    merged["EventGenerations"]]
];

(* Merges the tokens and events of a history, which is the same for all systems with the layout of multisetHistory.
   "Tokens" are the tokens that are kept, and "TokenRepresentatives" are the kept tokens that all tokens are merged
   into. *)

mergedHistoryLists[data_, rawToken1_, rawToken2_] := mergedHistoryLists[data, {{rawToken1, rawToken2}}];

mergedHistoryLists[data_, rawTokenLists : {___List}] := ModuleScope[
  tokenCount = data["Expressions"]["Length"];
  ruleIndices = Normal @ data["EventRuleIndices"];
  inputs = Normal @ data["EventInputs"];
  outputs = Normal @ data["EventOutputs"];
  generations = Normal @ data["EventGenerations"];

  (* Tokens and events are merged into the ones with the smallest indices, which keeps the initial event first. *)
  tokenRepresentatives = Range[tokenCount];
  tokensToMerge = Map[parseToken[tokenCount], rawTokenLists, {2}];

  (* Events that share a rule and inputs are different instantiations of the rule, so they are never merged with each
     other. If such lists of events get the same inputs, the events at the same positions in them are merged instead. *)
  instantiationLists = GatherBy[Range[Length[ruleIndices]], {ruleIndices[[#]], inputs[[#]]} &];

  While[Catenate[tokensToMerge] =!= {},
    tokenRepresentatives = mergeRepresentatives[tokenRepresentatives, tokensToMerge];
    (* {{{event, ...}, ...}, ...}, where the first level corresponds to new instantiationLists. Events with different
       output counts stay separate, because their outputs cannot be merged. *)
    eventsToMerge = Function[{sameInputInstantiationLists},
        Catenate[GatherBy[Sort[#], Length[outputs[[#]]] &] & /@ Flatten[sameInputInstantiationLists, {{2}, {1}}]]] /@
      GatherBy[instantiationLists, {ruleIndices[[First[#]]], tokenRepresentatives[[inputs[[First[#]]]]]} &];
    instantiationLists = Sort /@ Map[First, eventsToMerge, {2}];
    Scan[(generations[[First[#]]] = Min[generations[[#]]]) &, eventsToMerge, {2}];
    tokensToMerge = Catenate[Transpose[outputs[[#]]] & /@ Select[Catenate[eventsToMerge], Length[#] > 1 &]];
  ];

  events = Sort @ Catenate[instantiationLists];
  tokens = Union[tokenRepresentatives];
  newTokenIndices = ConstantArray[0, tokenCount];
  newTokenIndices[[tokens]] = Range[Length[tokens]];
  newTokenIndices = newTokenIndices[[tokenRepresentatives]];

  <|"Tokens" -> tokens,
    "TokenRepresentatives" -> tokenRepresentatives,
    "EventRuleIndices" -> ruleIndices[[events]],
    "EventInputs" -> (newTokenIndices[[#]] & /@ inputs[[events]]),
    "EventOutputs" -> (newTokenIndices[[#]] & /@ outputs[[events]]),
    "EventGenerations" -> generations[[events]]|>
];

declareMessage[
  General::invalidTokenLists, "Tokens `tokens` in `expr` should be a list of lists of tokens to merge."];

mergedHistoryLists[_, rawTokenLists_List] := throw[Failure["invalidTokenLists", <|"tokens" -> rawTokenLists|>]];

mergedHistoryLists[_, args___] := throwInvalidPropertyArgumentCount[2, Length[{args}]];

declareMessage[
  General::invalidToken,
  "Token `token` in `expr` should be an index from 1 to `tokenCount` or a MultihistoryToken with such an index."];

parseToken[tokenCount_][MultihistoryToken[index_] | index_] /; IntegerQ[index] && 1 <= index <= tokenCount := index;
parseToken[tokenCount_][token_] := throw[Failure["invalidToken", <|"token" -> token, "tokenCount" -> tokenCount|>]];

(* representatives maps every token to the smallest token it is merged with. Tokens in each of tokenLists are merged. *)

mergeRepresentatives[representatives_, tokenLists_] := With[{
    mergedRepresentatives = ConnectedComponents[
      Graph[Catenate[UndirectedEdge @@@ Partition[representatives[[#]], 2, 1] & /@ tokenLists]]]},
  Replace[representatives, Dispatch[Catenate[Thread[# -> Min[#]] & /@ mergedRepresentatives]], {1}]
];
