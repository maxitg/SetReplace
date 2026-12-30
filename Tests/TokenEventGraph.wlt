<|
  "TokenEventGraph" -> <|
    "init" -> (
      Attributes[Global`testUnevaluated] = {HoldAllComplete};
      Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];

      Global`vertexOption[graph_, option_] := KeySort @ Association[option /. Options[graph, option]];

      $sumsMultihistory = GenerateMultihistory[MultisetSubstitutionSystem[{a_, b_} /; a < b :> {a + b}]][Range[4]];
      $pathHistory = GenerateSingleHistory[MultisetSubstitutionSystem[{{x_, y_}, {y_, z_}} :> {{x, z}}]] @
        Partition[Range[17], 2, 1];
      $twoRulesHistory = GenerateSingleHistory[
        MultisetSubstitutionSystem[{{{x_, y_}} :> {{x, y, y}}, {{x_, y_, z_}} :> {x, {z}}}]] @ {{1, 2}};
      $largeHistory = GenerateSingleHistory[
        MultisetSubstitutionSystem[{{x_, y_}, {x_, z_}} :> Module[{w}, {{x, y}, {x, w}, {y, w}, {z, w}}]],
        MaxGeneration -> 6] @ {{0, 0}, {0, 0}, {0, 0}};
    ),
    "tests" -> With[{
        sumsMultihistory = $sumsMultihistory,
        pathHistory = $pathHistory,
        twoRulesHistory = $twoRulesHistory,
        largeHistory = $largeHistory,
        token = MultihistoryToken,
        event = MultihistoryEvent}, {
      (* Arguments *)
      testUnevaluated[TokenEventGraph[##] @ sumsMultihistory, {TokenEventGraph::unexpectedArguments}] & @@@
        {{1}, {1, opt -> 2}},
      testUnevaluated[TokenEventGraph[opt -> 2] @ sumsMultihistory, {TokenEventGraph::optx}],

      (* Vertices and edges *)
      VerificationTest[
        Through[{VertexList, EdgeList} @ TokenEventGraph @ pathHistory],
        {Join[token /@ Range[31], event /@ Range[15]],
         Join[
           Table[token[n] \[DirectedEdge] event[Quotient[n + 1, 2]], {n, 30}],
           Table[event[n] \[DirectedEdge] token[n + 16], {n, 15}]]},
        SameTest -> (Sort /@ #1 === Sort /@ #2 &)
      ],

      VerificationTest[
        Through[{VertexList, EdgeList} @ TokenEventGraph @
          GenerateMultihistory[MultisetSubstitutionSystem[#1], #2] @ #3],
        {#4, #5}
      ] & @@@ {
        {{1} :> {}, {}, {1, 2}, {token[1], token[2], event[1]}, {token[1] \[DirectedEdge] event[1]}},
        {{1} :> {2}, {}, {1, 1}, {token[1], token[2], token[3], token[4], event[1], event[2]},
         {token[1] \[DirectedEdge] event[1], token[2] \[DirectedEdge] event[2],
          event[1] \[DirectedEdge] token[3], event[2] \[DirectedEdge] token[4]}},
        {{1} :> {2}, MaxEvents -> 0, {1}, {token[1]}, {}}},

      VerificationTest @ AcyclicGraphQ @ TokenEventGraph @ largeHistory,
      VerificationTest @ LoopFreeGraphQ @ TokenEventGraph @ largeHistory,

      (* Layout has tokens and events of each generation in their own layers *)
      VerificationTest[
        Round[GraphEmbedding[TokenEventGraph @ pathHistory][[All, 2]]],
        Join[2 Floor[Log2[32 - Range[31]]], 2 Floor[Log2[16 - Range[15]]] + 1]
      ],

      (* VertexLabels *)
      VerificationTest[
        vertexOption[TokenEventGraph[VertexLabels -> #1] @ twoRulesHistory, VertexLabels],
        KeySort @ AssociationThread[{token[1], token[2], token[3], token[4], event[1], event[2]}, #2]
      ] & @@@ {
        {"Index", {1, 2, 3, 4, 1, 2}},
        {"Generation", {0, 1, 2, 2, 1, 2}},
        {"RuleIndex", {"", "", "", "", 1, 2}},
        {"Content",
         {HoldForm[{1, 2}], HoldForm[{1, 2, 2}], 1, HoldForm[{2}],
          {HoldForm[{1, 2}]} -> {HoldForm[{1, 2, 2}]}, {HoldForm[{1, 2, 2}]} -> {1, HoldForm[{2}]}}},
        {Automatic,
         MapThread[
           Placed[{#1, Row[{"Index: ", #2}]}, {After, Tooltip}] &,
           {{HoldForm[{1, 2}], HoldForm[{1, 2, 2}], 1, HoldForm[{2}], 1, 2}, {1, 2, 3, 4, 1, 2}}]},
        {_MultihistoryToken -> Placed["Index", Before], Append[Placed[#, Before] & /@ Range[4], Splice[{"", ""}]]},
        {_MultihistoryEvent :> 10 * "Index", {"", "", "", "", 10, 20}},
        {{token[1] -> "first", _ /; "Generation" === 2 -> "last"}, {"first", "", "last", "last", "", "last"}},
        {_ /; MatchQ["Content", {_, _}] -> "Content", {HoldForm[{1, 2}], "", "", "", "", ""}}},

      VerificationTest[
        Cases[
          GraphPlot[TokenEventGraph[VertexLabels -> #] @ pathHistory],
          Text[label : HoldForm[{1, 17}] | 1 | 17, ___] :> label,
          All],
        {HoldForm[{1, 17}]}
      ] & /@ {Automatic, _MultihistoryToken -> "Content", _MultihistoryToken -> Placed["Content", After]},

      (* VertexStyle *)
      VerificationTest[
        vertexOption[
          TokenEventGraph[VertexStyle -> {_MultihistoryToken -> Hue["Generation" / 10], event[2] -> Red}] @
            twoRulesHistory,
          VertexStyle],
        KeySort @ <|
          token[1] -> Hue[0], token[2] -> Hue[1 / 10], token[3] -> Hue[1 / 5], token[4] -> Hue[1 / 5],
          event[1] -> vertexOption[TokenEventGraph @ twoRulesHistory, VertexStyle][event[1]], event[2] -> Red|>
      ],

      VerificationTest[
        Options[TokenEventGraph[EdgeStyle -> Automatic, VertexStyle -> Automatic] @ sumsMultihistory,
                {EdgeStyle, VertexStyle}],
        Options[TokenEventGraph @ sumsMultihistory, {EdgeStyle, VertexStyle}]]
    }]
  |>
|>
