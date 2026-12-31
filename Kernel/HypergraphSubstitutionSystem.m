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

declareMessage[General::hypergraphEvolutionFailed, "libSetReplace failed to evaluate `expr`."];

generateHypergraphSubstitutionSystem[HypergraphSubstitutionSystem[rawRules___], init_, parameters_] := ModuleScope[
  rules = parseRules[rawRules];
  If[!$libSetReplaceAvailable, throw[Failure["noLibSetReplace", <||>]]];
  initVertices = distinctKeys @ Catenate @ init;
  maxEvents = toMachineLimit @ parameters[MaxEvents];
  evolution = cpp$hypergraphEvolve[
    encodeNestedLists[encodeRule /@ rules],
    encodeNestedLists @ encodeVertices[init, initVertices, Range @ Length @ initVertices],
    {toMachineLimit @ parameters[MaxGeneration], toMachineLimit @ parameters[MaxDestroyerEvents], maxEvents},
    $eventOrder];
  If[!ListQ[evolution], throw[Failure["hypergraphEvolutionFailed", <||>]]];
  {tokens, events} = decodeEvolution[evolution];
  names = vertexNames[initVertices, Max[Length[initVertices], tokens]];
  Multihistory[
    SetReplaceType[HypergraphSubstitutionSystem, 0],
    <|"Rules" -> rules,
      "TokenEventMultihistory" -> tokenEventMultihistory @ Join[
        <|"TerminationReason" -> If[Length[events["EventRuleIndices"]] - 1 === maxEvents, "MaxEvents", "Complete"],
          "Tokens" -> (names[[#]] & /@ tokens)|>,
        events]|>]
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

(* Vertices can be any expressions, but they are integers in libSetReplace. *)
encodeVertices[hypergraph_, vertices_, codes_] := Map[AssociationThread[vertices -> codes], hypergraph, {2}];

(* Vertices of rules are negative, which makes them placeholders. *)
encodeRule[rule_] := With[{vertices = distinctKeys @ Catenate @ Catenate[List @@ rule]},
  encodeVertices[#, vertices, -Range[Length[vertices]]] & /@ List @@ rule
];

vertexNames[initVertices_, vertexCount_] := Join[
  initVertices,
  (* Created vertices are named with the smallest positive integers that are not in the initial state, same as in
     WolframModel. *)
  Take[Complement[Range[vertexCount], initVertices], vertexCount - Length[initVertices]]
];

(* Conversion to Token Event Multihistory *)

declareTypeTranslation[
  toTokenEventMultihistory, SetReplaceType[HypergraphSubstitutionSystem, 0], SetReplaceType[TokenEventSystem, 0]];

toTokenEventMultihistory[multihistory_] := containedTokenEventMultihistory[multihistory];
