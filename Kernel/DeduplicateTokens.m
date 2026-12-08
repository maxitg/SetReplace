Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["DeduplicateTokens"]

SetUsage @ "
DeduplicateTokens[multihistory$, token$1, token$2] merges token$1 and token$2 of multihistory$ into a single token.
* Tokens are specified by their indices or as MultihistoryToken[index$].
* Events that have the same rule and the same sequence of inputs after merging are merged as well, together with their \
outputs, and so on recursively.
* A merged token keeps the contents of the token with the smallest index. The remaining tokens and events are \
renumbered preserving their order.
* The result is a folded multihistory, in which a token can have multiple creator events and be its own descendant. \
Unfold yields the multihistory it corresponds to.
";

SyntaxInformation[DeduplicateTokens] = {"ArgumentsPattern" -> {multihistoryOrToken_, token_, token_.}};

declareRawProperty[deduplicateTokens, SetReplaceType[MultisetSubstitutionSystem, 0], DeduplicateTokens];

deduplicateTokens[rawToken1_, rawToken2_][Multihistory[_, data_]] := ModuleScope[
  tokenCount = data["Expressions"]["Length"];
  ruleIndices = Normal @ data["EventRuleIndices"];
  inputs = Normal @ data["EventInputs"];
  outputs = Normal @ data["EventOutputs"];
  generations = Normal @ data["EventGenerations"];

  (* Tokens and events are merged into the ones with the smallest indices, which keeps the initial event first. *)
  tokenRepresentatives = Range[tokenCount];
  tokensToMerge = {parseToken[tokenCount] /@ {rawToken1, rawToken2}};

  (* Events that share a rule and inputs are different instantiations of the rule, so they are never merged with each
     other. If such lists of events get the same inputs, the events at the same positions in them are merged instead. *)
  instantiationLists = GatherBy[Range[Length[ruleIndices]], {ruleIndices[[#]], inputs[[#]]} &];

  While[tokensToMerge =!= {},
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

  multisetHistory[
    data["Rules"],
    data["TerminationReason"],
    Normal[data["Expressions"]][[tokens]],
    ruleIndices[[events]],
    newTokenIndices[[#]] & /@ inputs[[events]],
    newTokenIndices[[#]] & /@ outputs[[events]],
    generations[[events]]]
];

deduplicateTokens[args___][_] := throwInvalidPropertyArgumentCount[2, Length[{args}]];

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
