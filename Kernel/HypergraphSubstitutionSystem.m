Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["HypergraphSubstitutionSystem"]

SetUsage @ "
HypergraphSubstitutionSystem[input$ -> output$] is a rewriting system that replaces hyperedges matching input$ with \
output$.
HypergraphSubstitutionSystem[{input$1 -> output$1, input$2 -> output$2, $$}] uses multiple rules.
* input$i and output$i are hypergraphs, i.e., lists of hyperedges, each of which is a list of vertices.
* Vertices in the rules are placeholders. Each vertex in input$i can match any vertex, but it is the same one \
everywhere in input$i and output$i. Vertices that are only in output$i are created by each event.
HypergraphSubstitutionSystem should be used as the first argument in functions such as GenerateMultihistory.
";

SyntaxInformation[HypergraphSubstitutionSystem] = {"ArgumentsPattern" -> {rules_}};

declareSystem[HypergraphSubstitutionSystem,
              generateHypergraphSubstitutionSystem,
              _ ? hypergraphQ,
              {MaxGeneration, MaxDestroyerEvents, MaxEvents},
              True];

declareMessage[General::noLibSetReplace, "libSetReplace is required to evaluate `expr`, but it is not available."];
declareMessage[General::hypergraphEvolutionFailed, "libSetReplace failed to evaluate `expr`."];

generateHypergraphSubstitutionSystem[HypergraphSubstitutionSystem[rawRules___], init_, parameters_] := ModuleScope[
  rules = parseRules[rawRules];
  If[!$libSetReplaceAvailable, throw[Failure["noLibSetReplace", <||>]]];
  initVertices = DeleteDuplicates @ Catenate @ init;
  maxEvents = toMachineLimit @ parameters[MaxEvents];
  evolution = cpp$hypergraphEvolve[
    encodeNestedLists[encodeRule /@ rules],
    encodeNestedLists @ encodeVertices[init, initVertices, Range @ Length @ initVertices],
    {toMachineLimit @ parameters[MaxGeneration], toMachineLimit @ parameters[MaxDestroyerEvents], maxEvents},
    $eventOrder];
  If[!ListQ[evolution], throw[Failure["hypergraphEvolutionFailed", <||>]]];
  Multihistory[
    SetReplaceType[HypergraphSubstitutionSystem, 0],
    <|"Rules" -> rules, "TokenEventMultihistory" -> decodeEvolution[evolution, initVertices, maxEvents]|>]
];

(* Parsing *)

$rulePattern = (_ ? hypergraphQ) -> (_ ? hypergraphQ);
parseRules[rule : $rulePattern] := {rule};
parseRules[rules : {$rulePattern...}] := rules;
declareMessage[
  General::invalidHypergraphRules,
  "Rules `rules` must be a Rule such as {{1, 2}, {1, 3}} -> {{2, 3}} or a List of them. Each side of a rule is a " <>
  "List of hyperedges, which are Lists of vertices."];
parseRules[rawRules_] := throw[Failure["invalidHypergraphRules", <|"rules" -> rawRules|>]];
parseRules[rawRules___] /; !CheckArguments[HypergraphSubstitutionSystem[rawRules], 1] := throw[Failure[None, <||>]];

(* libSetReplace *)

importLibSetReplaceFunction[
  "hypergraphEvolve" -> cpp$hypergraphEvolve,
  {{Integer, 1, "Constant"},  (* rules *)
   {Integer, 1, "Constant"},  (* initial tokens *)
   {Integer, 1, "Constant"},  (* {max generation, max destroyer events, max events} *)
   {Integer, 1, "Constant"}}, (* event order *)
  {Integer, 1}];              (* tokens and events *)

(* This is {"ReverseSortedInputTokenIndices", "InputTokenIndices", "RuleIndex"}, which is the same as the default order
   of WolframModel. The codes are in libSetReplace/OrderingSpec.hpp. *)
$eventOrder = {1, 0, 2, 0, 3, 0};

(* libSetReplace only takes machine integers. Larger limits cannot be reached. Fractional ones allow the same events as
   their integer parts. *)
toMachineLimit[limit_] := If[limit >= Developer`$MaxMachineInteger, Developer`$MaxMachineInteger, Floor[limit]];

(* Vertices can be any expressions, but they are integers in libSetReplace. *)
encodeVertices[hypergraph_, vertices_, codes_] := Map[AssociationThread[vertices -> codes], hypergraph, {2}];

(* Vertices of rules are negative, which makes them placeholders. *)
encodeRule[rule_] := With[{vertices = DeleteDuplicates @ Catenate @ Catenate[List @@ rule]},
  encodeVertices[#, vertices, -Range[Length[vertices]]] & /@ List @@ rule
];

(* The format is described in libSetReplace/WolframLanguageAPI.hpp. *)
decodeEvolution[evolution_, initVertices_, maxEvents_] := ModuleScope[
  {tokenCount, eventCount} = evolution[[;; 2]];
  {tokenLengths, eventRules, eventGenerations, eventInputCounts, eventOutputCounts, contents} =
    TakeList[evolution[[3 ;;]], {tokenCount, eventCount, eventCount, eventCount, eventCount, All}];
  {tokenVertices, eventInputs} = TakeDrop[contents, Total[tokenLengths]];
  (* Created vertices are named with the smallest positive integers that are not in the initial state, same as in
     WolframModel. *)
  vertexCount = Max[Length[initVertices], tokenVertices];
  vertexNames = Join[
    initVertices, Take[Complement[Range[vertexCount], initVertices], vertexCount - Length[initVertices]]];
  tokenEventMultihistory[<|
    "TerminationReason" -> If[eventCount - 1 === maxEvents, "MaxEvents", "Complete"],
    "Tokens" -> TakeList[vertexNames[[tokenVertices]], tokenLengths],
    (* Indices start from 0 in libSetReplace, and the initial event has rule -1. *)
    "EventRuleIndices" -> eventRules + 1,
    "EventInputs" -> TakeList[eventInputs + 1, eventInputCounts],
    "EventOutputs" -> TakeList[Range[tokenCount], eventOutputCounts],
    "EventGenerations" -> eventGenerations|>]
];

(* Conversion to Token Event Multihistory *)

declareTypeTranslation[
  toTokenEventMultihistory, SetReplaceType[HypergraphSubstitutionSystem, 0], SetReplaceType[TokenEventSystem, 0]];

toTokenEventMultihistory[multihistory_] := containedTokenEventMultihistory[multihistory];
