Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["HypergraphSubstitutionSystem"]

PackageScope["hypergraphHistory"]

SetUsage @ "
HypergraphSubstitutionSystem[{input$1 -> output$1, input$2 -> output$2, $$}] is a rewriting system that replaces \
hyperedges matching input$i with the hyperedges output$i.
* input$i and output$i are lists of hyperedges, and a hyperedge is a list of vertices.
* Vertices in the rules are placeholders: the same vertex of input$i always matches the same vertex of the state, and \
the vertices that only appear in output$i are created by every event.
* input$i should not be empty, and its hyperedges should be connected through shared vertices.
HypergraphSubstitutionSystem should be used as the first argument in functions such as GenerateMultihistory.
";

SyntaxInformation[HypergraphSubstitutionSystem] = {"ArgumentsPattern" -> {rules_}};

declareSystem[HypergraphSubstitutionSystem,
              generateHypergraphSubstitutionSystem,
              _ ? hypergraphQ,
              {MaxGeneration, MaxDestroyerEvents, MaxEvents, TokenDeduplication},
              True];

declareMessage[
  General::noLowLevelImplementation,
  "HypergraphSubstitutionSystem in `expr` requires libSetReplace, which is not available."];

declareMessage[General::lowLevelError, "libSetReplace stopped with an error while evaluating `expr`."];

declareMessage[
  General::tokenDeduplicationNotMultiway,
  "TokenDeduplication in `expr` is only supported if MaxDestroyerEvents is Infinity."];

generateHypergraphSubstitutionSystem[HypergraphSubstitutionSystem[rawRules___], init_, parameters_] := ModuleScope[
  rules = parseRules[rawRules];
  If[!$libSetReplaceAvailable, throw[Failure["noLowLevelImplementation", <||>]]];
  (* libSetReplace only takes integers, and fractional limits allow the same events as their integer parts. *)
  {maxGeneration, maxDestroyerEvents, maxEvents} = Replace[
    parameters /@ {MaxGeneration, MaxDestroyerEvents, MaxEvents}, limit : Except[Infinity] :> Floor[limit], {1}];
  tokenDeduplication = parameters[TokenDeduplication];
  If[tokenDeduplication =!= None && maxDestroyerEvents =!= Infinity,
    throw[Failure["tokenDeduplicationNotMultiway", <||>]]];
  evolutionData = First @ setSubstitutionSystem$cpp[
    toPatternRules[integerVertexRule /@ rules, HypergraphSubstitutionSystem],
    init,
    <|$maxEvents -> maxEvents, $maxGenerationsLocal -> maxGeneration, $maxDestroyerEvents -> maxDestroyerEvents|>,
    False,
    Infinity,
    $eventOrderingFunctions /@ If[tokenDeduplication === None,
      (* The match with the oldest tokens is instantiated first, as in MultisetSubstitutionSystem, so that Unfold can
         recreate the events in the same order. *)
      {"OldestEdge", "RuleOrdering", "RuleIndex"}
    ,
      (* Events are instantiated generation by generation, so that the tokens that an event gets as its outputs
         instead of new ones are not of a later generation than the event. Otherwise, the events that use the new
         tokens could be missing because of MaxGeneration. *)
      {"LeastRecentEdge", "RuleOrdering", "RuleIndex"}
    ],
    $spacelike,
    None,
    Replace[tokenDeduplication, {"SameContext" -> $sameContext, "Alternatives" -> $alternatives}]];
  lastGeneration = Max[evolutionData["EventGenerations"]];
  hypergraphHistory[
    rules,
    Which[
      (* Events with existing tokens as outputs can make loops, so the unfolding can have events of generations that
         no event of the history has. *)
      tokenDeduplication =!= None, If[maxGeneration === Infinity, lastGeneration + 1, maxGeneration],
      (* If no matches are left, the unfolding should not have events of the next generation either. *)
      evolutionData["TerminationReason"] === $fixedPoint, lastGeneration + 1,
      True, Min[maxGeneration, lastGeneration + 1]],
    maxDestroyerEvents,
    Replace[
      evolutionData["TerminationReason"],
      {$maxEvents -> "MaxEvents",
       $fixedPoint | $maxGenerationsLocal -> "Complete",
       (* Any other reason means that libSetReplace did not create all the events, so the history is not returned. *)
       _ :> throw[Failure["lowLevelError", <||>]]}],
    (* setSubstitutionSystem$cpp names the created vertices with temporary symbols, which cannot be stored. They are
       replaced with the integers that follow the largest integer vertex of the initial state, in the order of
       creation. *)
    With[{
        createdVertices = DeleteCases[
          DeleteDuplicates @ Catenate @ evolutionData["AtomLists"][[Length[init] + 1 ;;]],
          Alternatives @@ Union[Catenate[init]]]},
      Replace[
        evolutionData["AtomLists"],
        Dispatch @ Thread[
          createdVertices -> Max[0, Cases[Catenate[init], _Integer]] + Range[Length[createdVertices]]],
        {2}]
    ],
    evolutionData["EventRuleIDs"],
    evolutionData["EventInputs"],
    evolutionData["EventOutputs"],
    evolutionData["EventGenerations"]]
];

(* Parsing *)

$hypergraphRulePattern = {___List} -> {___List};
parseRules[rule : $hypergraphRulePattern] := parseRules[{rule}];
parseRules[rules : {$hypergraphRulePattern...}] := (
  Scan[
    If[!connectedHyperedgesQ[First[#]], throw[Failure["ruleInputNotConnected", <|"rule" -> #|>]]] &, rules];
  rules
);
declareMessage[
  General::invalidHypergraphRules,
  "Rules `rules` in `expr` should be a rule or a list of rules of the form {{v1, v2, \[Ellipsis]}, \[Ellipsis]} -> " <>
  "{{v1, v3, \[Ellipsis]}, \[Ellipsis]}."];
parseRules[rawRules_] := throw[Failure["invalidHypergraphRules", <|"rules" -> rawRules|>]];
parseRules[rawRules___] /; !CheckArguments[HypergraphSubstitutionSystem[rawRules], 1] := throw[Failure[None, <||>]];

(* Rule inputs that libSetReplace can match. It finds the hyperedges of a match one by one through the vertices of
   the hyperedges it has already found, and stops with an error if no vertex leads to the remaining ones. *)

declareMessage[
  General::ruleInputNotConnected,
  "The input of the rule `rule` in `expr` should not be empty, and its hyperedges should be connected through " <>
  "shared vertices."];

connectedHyperedgesQ[{}] := False;
connectedHyperedgesQ[hyperedges_] := ModuleScope[
  vertexHyperedges = Values @ GroupBy[
    Catenate @ MapIndexed[Function[{hyperedge, index}, {#, First[index]} & /@ hyperedge], hyperedges], First -> Last];
  ConnectedGraphQ @ Graph[
    Range[Length[hyperedges]],
    DeleteDuplicates @ Catenate[UndirectedEdge @@@ Partition[DeleteDuplicates[#], 2, 1] & /@ vertexHyperedges]]
];

(* Integers instead of the vertices of a rule. toPatternRules finds the vertices by matching them as patterns, so a
   vertex such as x_ would stand for the other vertices as well. *)

integerVertexRule[rule_] := With[{indices = First /@ PositionIndex[Hold /@ Catenate[Catenate[List @@ rule]]]},
  Map[indices[Hold[#]] &, rule, {3}]
];

(* History *)

(* The history has the same layout as in MultisetSubstitutionSystem, including the initial event and deduplicated
   tokens, see multisetHistory. "Rules" are hypergraph rules, and "Expressions" are hyperedges.

   "MaxGeneration" is the generation up to which the history describes the evolution: the unfolding of a folded
   history is only expected to be correct up to it. Nothing but the lists is stored, in particular, no handle to a
   libSetReplace object, so that the multihistory can be saved and used in other kernels. *)

hypergraphHistory[rules_, maxGeneration_, maxDestroyerEvents_, historyLists__] := Multihistory[
  SetReplaceType[HypergraphSubstitutionSystem, 0],
  Join[
    Last @ multisetHistory[rules, historyLists],
    <|"MaxGeneration" -> maxGeneration, "MaxDestroyerEvents" -> maxDestroyerEvents|>]];
