Package["SetReplace`"]

PackageImport["GeneralUtilities`"]

PackageScope["setSubstitutionSystem$cpp"]
PackageScope["encodeNestedLists"]

importLibSetReplaceFunction[
  "hypergraphSubstitutionSystemCreate" -> cpp$setInitialize,
  {Integer,                  (* set ID *)
   {Integer, 1, "Constant"}, (* rules *)
   {Integer, 1, "Constant"}, (* event selection functions for rules *)
   {Integer, 1, "Constant"}, (* initial set *)
   Integer,                  (* event selection function *)
   {Integer, 1, "Constant"}, (* ordering function index, forward / reverse, function, forward / reverse, ... *)
   Integer,                  (* event deduplication *)
   Integer},                 (* random seed *)
  "Void"];

importLibSetReplaceFunction[
  "hypergraphSubstitutionSystemReplace" -> cpp$setReplace,
  {Integer,                   (* set ID *)
   {Integer, 1, "Constant"},  (* {events, generations, atoms, max expressions per atom, expressions} *)
   Real},                     (* time constraint *)
  "Void"];

importLibSetReplaceFunction[
  "hypergraphSubstitutionSystemTokens" -> cpp$setExpressions,
  {Integer},     (* set ID *)
  {Integer, 1}]; (* expressions *)

importLibSetReplaceFunction[
  "hypergraphSubstitutionSystemEvents" -> cpp$setEvents,
  {Integer},     (* set ID *)
  {Integer, 1}]; (* expressions *)

importLibSetReplaceFunction[
  "hypergraphSubstitutionSystemMaxCompleteGeneration" -> cpp$maxCompleteGeneration,
  {Integer}, (* set ID *)
  Integer];  (* generation *)

importLibSetReplaceFunction[
  "hypergraphSubstitutionSystemTerminationReason" -> cpp$terminationReason,
  {Integer}, (* set ID *)
  Integer];  (* reason *)

(* The following code turns a nested list into a single list, prepending sizes of each sublist. I.e., {{a}, {b, c, d}}
   becomes {2, 1, a, 3, b, c, d}, where the first 2 is the length of the entire list, and 1 and 3 are the lengths of
   sublists. *)
(* This format is used to pass both rules and set data into libSetReplace over LibraryLink *)

encodeNestedLists[list_List] := Flatten @ {Length @ list, encodeNestedLists /@ list};
encodeNestedLists[arg_] := arg;

(* This is the reverse, used to decode set data (a list of expressions) from libSetReplace *)

decodeAtomLists[list_List] := ModuleScope[
  count = list[[1]];
  atomPointers = list[[2 ;; (count + 1) + 1]];
  atomRanges = Partition[atomPointers, 2, 1];
  list[[#[[1]] ;; #[[2]] - 1]] & /@ atomRanges
];

(* Similar function for the events *)

decodeEvents[list_List] := ModuleScope[
  count = list[[1]];
  {ruleIDs, inputPointers, outputPointers, generations} =
    Transpose[Partition[list[[2 ;; 4 (count + 1) + 1]], 4]];
  {inputRanges, outputRanges} = Partition[#, 2, 1] & /@ {inputPointers, outputPointers};
  {inputLists, outputLists} = Map[list[[#[[1]] ;; #[[2]] - 1]] &, {inputRanges, outputRanges}, {2}];
  <|$eventRuleIDs -> Most[ruleIDs] + 1, (* Remove the fake event at the end *)
    $eventInputs -> inputLists + 1, (* C++ indexing starts from 0 *)
    $eventOutputs -> outputLists + 1,
    $eventGenerations -> Most[generations]|>
];

(* Check if we have simple anonymous rules and use C++ library in that case *)

ruleAtoms[left_ :> right_] := ModuleScope[
  leftVertices = Union @ Catenate[left[[1]]];
  leftAtoms = Select[leftVertices, AtomQ];
  patterns = Complement[leftVertices, leftAtoms];
  (* HoldComplete rather than Hold, which evaluates Evaluate[...] among its arguments. *)
  patternSymbols = Map[HoldComplete, patterns, {2}][[All, 1]];
  createdAtoms = Map[HoldComplete, HoldComplete[right], {3}][[1, 1]];
  rightAtoms = Complement[
    Union @ Catenate @ Map[HoldComplete, HoldComplete[right], {4}][[1, 2]],
    Join[patternSymbols, createdAtoms]];
  (* Constants on the right-hand side (e.g., I or 1/2) are evaluated once, so that they refer to the same vertices as
     the evaluated atoms in the set and on the left-hand side. *)
  rightAtomValues = AssociationMap[heldEvaluate, rightAtoms];
  (* {global, local, values of right-hand side constants} *)
  {Union @ Join[HoldComplete /@ leftAtoms, Values[rightAtomValues]],
    Union @ Join[patternSymbols, createdAtoms],
    rightAtomValues}
];

heldEvaluate[HoldComplete[x_]] := With[{value = x}, HoldComplete[value]];

ruleAtomsToIndices[left_ :> right_, globalIndex_, localIndex_, rightAtomValues_] := ModuleScope[
  newLeft = Replace[
    left[[1]],
    {x_ ? AtomQ :> globalIndex[HoldComplete[x]],
      x_Pattern :> localIndex[Map[HoldComplete, x, {1}][[1]]]},
    {2}];
  newRight = Replace[
    Map[HoldComplete, HoldComplete[right], {4}][[1, 2]],
    x_ :> Lookup[localIndex, x, globalIndex[rightAtomValues[x]]],
    {2}];
  newLeft -> newRight
];

$unset = -1;
$maxInt64 = 2^63 - 1;
$maxUInt32 = 2^32 - 1;

(* LibraryLink only accepts machine-size numbers. Larger limits can never be reached, so they are passed as disabled. *)
$unreachableStepLimit = _Integer ? (# > Developer`$MaxMachineInteger &);
$unreachableTimeConstraint = _ ? (# > $MaxMachineNumber &);

$terminationReasonCodes = <|
  0 -> $notTerminated,
  1 -> $maxEvents,
  2 -> $maxGenerationsLocal,
  3 -> $maxFinalVertices,
  4 -> $maxFinalVertexDegree,
  5 -> $maxFinalExpressions,
  6 -> $fixedPoint,
  7 -> $Aborted,
  8 -> $timeConstraint
|>;

(* GlobalSpacelike is syntactic sugar for "EventSelectionFunction" -> "MultiwaySpacelike", "MaxDestroyerEvents" -> 1 *)

maxDestroyerEvents[_, $globalSpacelike] = 1;
maxDestroyerEvents[Automatic | _ ? MissingQ | Infinity | $unreachableStepLimit, _] = $maxInt64;
maxDestroyerEvents[n_, _] := n;

(* 0 -> All
   1 -> Spacelike *)

eventSelectionCodes[eventSelectionFunction_, ruleCount_] :=
  ConstantArray[eventSelectionFunction /. {None -> 0, ($globalSpacelike | $spacelike) -> 1}, ruleCount];

$orderingFunctionCodes = <|
  $sortedExpressionIDs -> 0,
  $reverseSortedExpressionIDs -> 1,
  $expressionIDs -> 2,
  $ruleIndex -> 3,
  $any -> 4,
  $forward -> 0,
  $backward -> 1
|>;

$eventDeduplicationCodes = <|
  None -> 0,
  $sameInputSetIsomorphicOutputs -> 1
|>;

General::lowLevelInitFailed = "Low level implementation failed to initialize the evolution.";

setSubstitutionSystem$cpp[
        caller_, rules_, set_, stepSpec_, returnOnAbortQ_, timeConstraint_, eventOrderingFunction_,
        eventSelectionFunction_, eventDeduplication_] /;
      $libSetReplaceAvailable := ModuleScope[
  canonicalRules = toCanonicalRules[rules];
  setAtoms = HoldComplete /@ Union[Catenate[set]];
  atomsInRules = ruleAtoms /@ canonicalRules;
  globalAtoms = Union @ Join[setAtoms, Catenate[atomsInRules[[All, 1]]]];
  globalIndex = Association @ Thread[globalAtoms -> Range[Length[globalAtoms]]];
  mappedSet = Map[globalIndex, Map[HoldComplete, set, {2}], {2}];
  localIndices =
    Association @ Thread[#[[2]] -> - Range[Length[#[[2]]]]] & /@ atomsInRules;
  mappedRules = Table[
    ruleAtomsToIndices[
      canonicalRules[[K]],
      globalIndex,
      localIndices[[K]],
      atomsInRules[[K, 3]]],
    {K, Length[canonicalRules]}];
  setHandle = CreateManagedLibraryExpression["SetReplace", managedSet];
  setID = ManagedLibraryExpressionID[setHandle, "SetReplace"];
  initResult = cpp$setInitialize[
    setID,
    encodeNestedLists[List @@@ mappedRules],
    eventSelectionCodes[eventSelectionFunction, Length[canonicalRules]],
    encodeNestedLists[mappedSet],
    maxDestroyerEvents[stepSpec[$maxDestroyerEvents], eventSelectionFunction],
    Catenate[Replace[eventOrderingFunction, $orderingFunctionCodes, {2}]],
    Replace[eventDeduplication, $eventDeduplicationCodes],
    RandomInteger[{0, $maxUInt32}]
  ];
  (* Null on success. Otherwise, a LibraryFunctionError, or the unevaluated call if LibraryLink rejected an argument. *)
  If[initResult =!= Null,
    Message[caller::lowLevelInitFailed];
    Return[$Failed]
  ];

  (* Record aborts. One that the caller holds in AbortProtect runs the handler without stopping this function, so
     without the record, the evolution would look complete although it didn't finish. *)
  abortedQ = False;
  (* Pass user aborts on to the caller unless returnOnAbortQ, with PropagateAborts rather than Abort[] in the handler:
     CheckAbort also runs the handler for TimeConstrained and MemoryConstrained aborts, and a new Abort[] would replace
     them with a user abort, which TimeConstrained and MemoryConstrained do not catch. *)
  CheckAbort[
    cpp$setReplace[
      setID,
      stepSpec /@ {
          $maxEvents, $maxGenerationsLocal, $maxFinalVertices, $maxFinalVertexDegree, $maxFinalExpressions} /.
        {Infinity | (_ ? MissingQ) | $unreachableStepLimit -> $maxInt64},
      Replace[timeConstraint, Infinity | $unreachableTimeConstraint -> $unset]]
  ,
    abortedQ = True
  ,
    PropagateAborts -> If[returnOnAbortQ, Automatic, True]
  ];

  terminationReason = If[abortedQ, $Aborted, $terminationReasonCodes[cpp$terminationReason[setID]]];
  If[MemberQ[{$timeConstraint, $Aborted}, terminationReason] && !returnOnAbortQ, Return @ $Aborted];
  terminationReason = Replace[terminationReason, $notTerminated -> $timeConstraint];

  numericAtomLists = decodeAtomLists[cpp$setExpressions[setID]];
  events = decodeEvents[cpp$setEvents[setID]];
  (* Assign in the handler and return after CheckAbort, as CheckAbort gives $Aborted instead of the handler's value when
     it passes on an abort that the caller holds in AbortProtect. *)
  CheckAbort[
    maxCompleteGeneration =
      Replace[cpp$maxCompleteGeneration[setID], LibraryFunctionError[___] -> Missing["Unknown", $Aborted]]
  ,
    maxCompleteGeneration = Missing["Unknown", $Aborted];
    abortedQ = True
  ,
    PropagateAborts -> If[returnOnAbortQ, Automatic, True]
  ];
  If[abortedQ && !returnOnAbortQ, Return @ $Aborted];

  resultAtoms = Union[Catenate[numericAtomLists]];
  inversePartialGlobalMap = Association[Reverse /@ Normal @ globalIndex];
  inverseGlobalMap = Association @ Thread[resultAtoms
    -> (Lookup[inversePartialGlobalMap, #, Unique["v", {Temporary}]] & /@ resultAtoms)];
  WolframModelEvolutionObject[Join[
    <|$version -> 2,
      $rules -> rules,
      $maxCompleteGeneration -> maxCompleteGeneration,
      $terminationReason -> terminationReason,
      $atomLists -> ReleaseHold @ Map[inverseGlobalMap, numericAtomLists, {2}]|>,
    events]]
];
