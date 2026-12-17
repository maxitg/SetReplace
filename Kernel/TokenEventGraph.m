Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["TokenEventGraph"]
PackageExport["MultihistoryToken"]
PackageExport["MultihistoryEvent"]

SetUsage @ "
TokenEventGraph[multihistory$] yields the token-event graph of a multihistory$.
TokenEventGraph[multihistory$, opts$] uses Graph options opts$.
* Token-event graph is a bipartite graph showing input and output tokens of every event.
* Its vertices are MultihistoryToken[n$] and MultihistoryEvent[n$].
* \"Index\", \"Content\", \"RuleIndex\" and \"Generation\" in VertexLabels and VertexStyle are replaced with the \
corresponding values for each vertex.
";

SetUsage @ "
MultihistoryToken[n$] represents token number n$ of a multihistory in TokenEventGraph.
";

SyntaxInformation[MultihistoryToken] = {"ArgumentsPattern" -> {n_}};

SetUsage @ "
MultihistoryEvent[n$] represents event number n$ of a multihistory in TokenEventGraph.
";

SyntaxInformation[MultihistoryEvent] = {"ArgumentsPattern" -> {n_}};

Options[TokenEventGraph] = Options[tokenEventGraph] = Normal @ Merge[{Options[Graph], {Background -> Automatic}}, Last];

SyntaxInformation[TokenEventGraph] = {
  "ArgumentsPattern" -> {multihistory_, OptionsPattern[]},
  "OptionNames" -> Options[TokenEventGraph][[All, 1]]};

declareRawProperty[tokenEventGraph, SetReplaceType[MultisetSubstitutionSystem, 0], TokenEventGraph];

tokenEventGraph[opts : OptionsPattern[]][Multihistory[_, data_]] := ModuleScope[
  checkIfKnownOptions[tokenEventGraph, {opts}];
  tokenCount = data["Expressions"]["Length"];
  eventCount = data["EventOutputs"]["Length"] - 1;
  inputsToEvents = Catenate[Thread /@ Thread[
    Map[MultihistoryToken, Rest @ Normal[data["EventInputs"]], {2}] -> MultihistoryEvent /@ Range[eventCount]]];
  eventsToOutputs = Catenate[Thread /@ Thread[
    MultihistoryEvent /@ Range[eventCount] -> Map[MultihistoryToken, Rest @ Normal[data["EventOutputs"]], {2}]]];
  vertexList = Join[MultihistoryToken /@ Range[tokenCount], MultihistoryEvent /@ Range[eventCount]];
  result = Graph[
    vertexList,
    Join[inputsToEvents, eventsToOutputs],
    VertexStyle -> parseVertexStyleRules[data][OptionValue[VertexStyle]],
    EdgeStyle -> Replace[OptionValue[EdgeStyle], Automatic -> style[$lightTheme][$causalEdgeStyle]],
    VertexLabels -> parseLabelRules[data][OptionValue[VertexLabels]],
    GraphLayout -> Replace[
      OptionValue[GraphLayout],
      Automatic :> {
        "LayeredDigraphEmbedding",
        "VertexLayerPosition" -> Replace[
          vertexList,
          parseElementRules[data, 0, 0][
            {_MultihistoryToken -> -(2 * "Generation"), _MultihistoryEvent -> -(2 * "Generation" - 1)}],
          {1}]}],
    Background -> Replace[OptionValue[Background], Automatic -> style[$lightTheme][$tokenEventGraphBackground]],
    opts];
  If[!GraphQ[result], throw[Failure[None, <||>]]];
  result
];

declareMessage[TokenEventGraph::unexpectedArguments,
               "Only Multihistory and options are expected as TokenEventGraph arguments in `expr`"];
tokenEventGraph[___][_] := throw[Failure["unexpectedArguments", <||>]];

parseVertexStyleRules[data_][Automatic] := parseVertexStyleRules[data] @ {};

parseVertexStyleRules[data_][arg_] :=
  parseElementRules[data, style[$lightTheme][$tokenVertexStyle], style[$lightTheme][$eventVertexStyle]][arg];

parseLabelRules[data_][Automatic] := parseLabelRules[data] @ {
  _MultihistoryToken -> Placed[{"Content", Row[{"Index: ", "Index"}]}, {After, Tooltip}],
  _MultihistoryEvent ->
    Placed[{If[Length[data["Rules"]] > 1, "RuleIndex", ""], Row[{"Index: ", "Index"}]}, {After, Tooltip}]
};

parseLabelRules[data_][arg_] := parseElementRules[data, "", "", tokenLabel][arg];

(* Graph would draw the elements of a list as separate labels. *)

tokenLabel[token_List] := HoldForm[token];
tokenLabel[token_] := token;

parseElementRules[data_, args__][arg_] := parseElementRules[data, args][_ -> arg];

parseElementRules[data_, args__][rule : _Rule | _RuleDelayed] := parseElementRules[data, args][{rule}];

tokenPropertyRules[data_, n_, tokenFunction_] := <|
  "Index" -> n,
  "Content" :> tokenFunction[data["Expressions"]["Part", n]],
  "RuleIndex" -> "",
  "Generation" :> data["EventGenerations"]["Part", data["ExpressionCreatorEvents"]["Part", n]]
|>;

eventPropertyRules[data_, n_, tokenFunction_] := <|
  "Index" -> n,
  "Content" :> Rule @@
    (tokenFunction[data["Expressions"]["Part", #]] & /@ data[#]["Part", n + 1] & /@ {"EventInputs", "EventOutputs"}),
  "RuleIndex" :> data["EventRuleIndices"]["Part", n + 1],
  "Generation" :> data["EventGenerations"]["Part", n + 1]
|>;

(* tokenFunction is only applied on the right-hand sides, so that conditions on the left can use the original tokens. *)

parseElementRules[data_, defaultToken_, defaultEvent_, tokenFunction_ : Identity][
    rules : {(_Rule | _RuleDelayed)...}] :=
  #1[n_] :> Replace[
      #1[n],
      Append[MapAt[ReplaceAll[#2[data, n, Identity]], rules, {All, 1}] /. #2[data, n, tokenFunction], _ -> #3]] & @@@
    {{MultihistoryToken, tokenPropertyRules, defaultToken}, {MultihistoryEvent, eventPropertyRules, defaultEvent}};
