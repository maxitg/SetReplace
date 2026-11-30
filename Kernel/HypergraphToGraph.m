Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageExport["HypergraphToGraph"]

(* Documentation *)

SetUsage @ "
HypergraphToGraph[hypergraph$, method$] uses method$ to convert hypergraph$ to a Graph.
";

(* Options *)
Options[HypergraphToGraph] = Options[Graph];

(* SyntaxInformation *)
SyntaxInformation[HypergraphToGraph] = {
  "ArgumentsPattern" -> {hypergraph_, method_, OptionsPattern[]},
  "OptionNames" -> Options[HypergraphToGraph][[All, 1]]};

(* Methods *)
$validMethods = {
  "DirectedDistancePreserving",
  "StructurePreserving",
  "UndirectedDistancePreserving"};

(* Error messages *)
HypergraphToGraph::invalidMethod = StringJoin[{
  "The argument at position 2 in `1` is not ",
  listToSentence @ $validMethods,
  "."}];

(* Autocompletition *)
 With[{methods = $validMethods},
   FE`Evaluate[FEPrivate`AddSpecialArgCompletion["HypergraphToGraph" -> {0, methods}]]];

(* Argument count *)
HypergraphToGraph[args___] := 0 /;
  !Developer`CheckArgumentCount[HypergraphToGraph[args], 2, 2] && False;

(* main *)
expr : HypergraphToGraph[
      hypergraph_,
      method_,
      opts : OptionsPattern[]] /; recognizedOptionsQ[expr, HypergraphToGraph, {opts}] :=
  ModuleScope[
    res = Catch[hypergraphToGraph[HoldForm @ expr, hypergraph, method, opts]];
    res /; res =!= $Failed
  ];

(* helper *)
(* Each part is a {vertices, edges} pair. Graph is only called once, on the joined lists, because options such as
   VertexLabels -> {1 -> "a"} or positional VertexCoordinates are not valid for the parts. *)
graphJoin[{}, opts___] := Graph[{}, opts];
graphJoin[parts : {{_List, _List}..}, opts___] := With[{
    vertices = Sort @ Union @ Catenate[parts[[All, 1]]],
    edges = Sort @ Catenate[parts[[All, 2]]]},
  Graph[vertices, edges, opts]
];

(* Distance preserving *)
toDistancePreserving[{directedness_, hyperedge_}] :=
  {hyperedge, directedness @@@ Subsets[hyperedge, {2}]};

hypergraphToGraph[
    _,
    hypergraph_ ? hypergraphQ,
    method : "DirectedDistancePreserving" | "UndirectedDistancePreserving",
    opts : OptionsPattern[]] :=
  With[{directedness = Switch[method, "DirectedDistancePreserving", DirectedEdge, _, UndirectedEdge]},
    graphJoin[
      toDistancePreserving[{directedness, #}] & /@ hypergraph,
      opts]
  ];

(* Structure preserving *)
toStructurePreserving[{hyperedgeIndex_, {}}] :=
  {{{"Hyperedge", hyperedgeIndex, 0}}, {}};
toStructurePreserving[{hyperedgeIndex_, hyperedge_}] := ModuleScope[
  hyperedgeVertices = Table[
    {"Hyperedge", hyperedgeIndex, vertexPositionIndex},
    {vertexPositionIndex, 1, Length @ hyperedge}];
  vertexVertices = {"Vertex", #} & /@ hyperedge;
  {
    Join[hyperedgeVertices, vertexVertices],
    Join[
      DirectedEdge @@@ Partition[hyperedgeVertices, 2, 1],
      Thread[DirectedEdge[hyperedgeVertices, vertexVertices]]]}
];

hypergraphToGraph[_, hypergraph_ ? hypergraphQ, "StructurePreserving", opts : OptionsPattern[]] :=
  With[{
      hyperedgeParts = MapIndexed[toStructurePreserving[{#2[[1]], #1}] &, hypergraph]},
    graphJoin[
      hyperedgeParts,
      VertexStyle -> Replace[OptionValue[Graph, {opts}, VertexStyle],
        Automatic -> {{"Hyperedge", _, _} -> style[$lightTheme][$structurePreservingHyperedgeVertexStyle]}],
      EdgeStyle -> Replace[OptionValue[Graph, {opts}, EdgeStyle],
        Automatic -> {Rule[
          DirectedEdge[{"Hyperedge", _, _}, {"Hyperedge", _, _}],
          style[$lightTheme][$structurePreservingHyperedgeToHyperedgeEdgeStyle]]}],
      opts]
  ];

(* Incorrect arguments messages *)
hypergraphToGraph[expr_, hypergraph_ ? (Not @* hypergraphQ), ___] :=
  (Message[HypergraphToGraph::invalidHypergraph, 1, HoldForm @ expr];
  Throw[$Failed]);

hypergraphToGraph[expr_, _, method_, ___] /; !MemberQ[$validMethods, method] :=
  (Message[HypergraphToGraph::invalidMethod, HoldForm @ expr];
  Throw[$Failed]);
