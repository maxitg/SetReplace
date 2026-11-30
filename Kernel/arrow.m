Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["arrow"]

(* If the vertices overlap, the edge is hidden under them, and there is no room for an arrowhead. *)
arrow[shape_, arrowheadLength_, vertexSize_][pts_] /; vertexSize > 0 && lineLength[pts] <= 2 vertexSize := {};

arrow[shape_, requestedArrowheadLength_, vertexSize_][pts_] := ModuleScope[
  (* The arrowhead should not be longer than the visible part of the edge. *)
  arrowheadLength = Min[requestedArrowheadLength, lineLength[pts] - 2 vertexSize];
  ptsStartToArrowEnd = lineTake[pts, vertexSize ;; - vertexSize];
  ptsStartToLineEnd = lineTake[ptsStartToArrowEnd, 0 ;; - arrowheadLength];
  {
    Line[ptsStartToLineEnd],
    If[Length[ptsStartToArrowEnd] > 1 && arrowheadLength > 0,
      If[MatchQ[shape, Polygon[{{_ ? NumericQ, _ ? NumericQ}...}]], polygonArrowhead, arrowhead][
        shape,
        Last[ptsStartToArrowEnd],
        Normalize[ptsStartToArrowEnd[[-1]] - ptsStartToLineEnd[[-1]]],
        arrowheadLength]
    ,
      Nothing
    ]
  }
];

polygonArrowhead[shape_, endPt_, {0 | 0., 0 | 0.}, length_] := {};

polygonArrowhead[shape_, endPt_, direction_, length_] := With[{
    rotationMatrix = RotationMatrix[{{1, 0}, direction}]},
  Polygon[Transpose[rotationMatrix.Transpose[length shape[[1]]] + endPt]]
];

arrowhead[shape_, endPt_, {0 | 0., 0 | 0.}, length_] := {};

arrowhead[shape_, endPt_, direction_, length_] :=
  (Translate[#, endPt] &) @
  (Rotate[#, {{1, 0}, direction}] &) @
  (Scale[#, length, {0, 0}] &) @
  shape;

lineLength[pts_] := Total[EuclideanDistance @@@ Partition[pts, 2, 1]];

lineTake[pts_, start_ ;; end_] := Reverse[lineDrop[Reverse[lineDrop[pts, start]], -end]];

lineDrop[pts_, length_] /; Length[pts] > 2 := With[{
    firstSegmentLength = EuclideanDistance @@ pts[[{1, 2}]]},
  If[firstSegmentLength <= length,
    lineDrop[Rest[pts], length - firstSegmentLength]
  ,
    Join[lineDrop[pts[[{1, 2}]], length], Drop[pts, 2]]
  ]
];

lineDrop[{pt1_, pt2_}, length_] := {pt1 + Normalize[pt2 - pt1] * length, pt2};

lineDrop[pts : ({_} | {}), _] := pts;
