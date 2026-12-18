Package["SetReplace`"]

(* Some utility functions are used for, e.g., constructing messages, and thus this file should be loaded early.
   (Files are loaded lexicographically.) *)

PackageScope["fromCounts"]
PackageScope["multisetIntersection"]
PackageScope["multisetUnion"]
PackageScope["multisetComplement"]
PackageScope["multisetFilterRules"]
PackageScope["toCanonicalHypergraphForm"]
PackageScope["vertexList"]
PackageScope["connectedHypergraphQ"]
PackageScope["mapHold"]
PackageScope["heldPart"]
PackageScope["hypergraphQ"]
PackageScope["listToSentence"]
PackageScope["recognizedOptionsQ"]
PackageScope["checkAbort"]

fromCounts[association_] := Catenate @ KeyValueMap[ConstantArray] @ association;

multisetIntersection[sets___] := fromCounts[Merge[KeyIntersection[Counts /@ {sets}], Min]];

multisetUnion[sets___] := fromCounts[Merge[Counts /@ {sets}, Max]];

multisetComplement[set1_, set2_] := fromCounts[Select[# > 0 &][Merge[{Counts[set1], -Counts[set2]}, Total]]];

multisetFilterRules[rules_, filter_] := Catenate @ MapThread[
  Function[{keyValues, count}, keyValues[[1]] -> # & /@ Take[keyValues[[2]], UpTo[count]]],
  {Normal @ KeySort @ KeyTake[Merge[Association /@ Join[rules, # -> Nothing & /@ filter], # &], filter],
    Values @ KeySort @ Counts[filter]}];

toCanonicalHypergraphForm[edge : Except[_List]] := toCanonicalHypergraphForm[{edge}];

toCanonicalHypergraphForm[edges_List] := toCanonicalEdgeForm /@ edges;

toCanonicalEdgeForm[edge : Except[_List]] := {edge};

toCanonicalEdgeForm[edge_List] := edge;

vertexList[canonicalHypergraph_ ? hypergraphQ] := Sort @ Union @ Catenate @ canonicalHypergraph;

vertexList[edges_] := vertexList[toCanonicalHypergraphForm @ edges];

connectedHypergraphQ[edges_] := ConnectedGraphQ[Graph[Catenate[toNormalEdges /@ toCanonicalHypergraphForm[edges]]]];

toNormalEdges[edge_] := UndirectedEdge @@@ Partition[edge, 2, 1, 1];

SetAttributes[mapHold, HoldFirst];

mapHold[expr_, level_ : {1}] := Map[Hold, Unevaluated[expr], level];

SetAttributes[heldPart, HoldFirst];

heldPart[expr_, part__Integer] := Extract[Unevaluated[expr], {part}, Hold];

hypergraphQ = MatchQ[#, {___List}] &;

General::invalidHypergraph =
  "The argument at position `1` in `2` is not a valid hypergraph.";

listToSentence[list_List] :=
  StringJoin @ Replace[ToString[#, InputForm] & /@ list, {{a__, b_} :> {Riffle[{a}, ", "], " or ", b}}];

Attributes[recognizedOptionsQ] = {HoldFirst};
recognizedOptionsQ[expr_, func_, opts_] := With[{unrecognizedOptions = FilterRules[opts, Except[Options[func]]]},
  If[unrecognizedOptions === {},
    True
  ,(* else, some options are not recognized *)
    Message[func::optx, unrecognizedOptions[[1]], Defer[expr]];
    False
  ]
];

(* checkAbort[expr, failExpr] and checkAbort[expr, failExpr, PropagateAborts -> value] work like CheckAbort with the
   PropagateAborts option, which was added in Wolfram Language 13.2. Replace checkAbort with CheckAbort once the minimum
   supported version is 13.2 or later.
   PropagateAborts -> True is needed where a user abort must reach the caller. Calling Abort[] from failExpr instead
   breaks TimeConstrained and MemoryConstrained: CheckAbort evaluates failExpr for their aborts as well (for
   TimeConstrained, since 13.2), and the new Abort[] replaces them with a user abort, which TimeConstrained and
   MemoryConstrained do not catch.
   Before 13.2, CheckAbort absorbs user aborts and MemoryConstrained aborts, and does not stop TimeConstrained aborts.
   PropagateAborts -> True is emulated by calling Abort[] after failExpr, so there it can turn MemoryConstrained
   aborts into user aborts. Other values are not supported. PropagateAborts is not a System` symbol there, so the
   option is recognized by its name. *)
Attributes[checkAbort] = {HoldAll};
If[$VersionNumber >= 13.2,
  checkAbort[args___] := CheckAbort[args];
,
  checkAbort[expr_, failExpr_, option_Symbol -> value_] /; SymbolName[option] === "PropagateAborts" :=
    If[value === True, CheckAbort[expr, failExpr; Abort[]], CheckAbort[expr, failExpr]];
  checkAbort[expr_, failExpr_] := CheckAbort[expr, failExpr];
];
