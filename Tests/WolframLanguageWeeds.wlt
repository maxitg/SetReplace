(* These tests assert the current, wrong behavior of Wolfram Language pattern matcher weeds that SetReplace works
   around. When one starts failing, WL has fixed the weed: remove the matching workaround in sequencePatternLengthRange
   in Kernel/MultisetSubstitutionSystem.m together with the test. *)
<|
  "Wolfram Language Pattern Matcher Weeds" -> <|
    "tests" -> If[$VersionNumber >= 15.0, (* checked on 15.0 only; #771 can drop this guard *)
      {
        (* RepeatedNull with a maximum of 0 matches one repetition next to x_.
           Workaround: a maximum count of 0 counts as 1. *)
        VerificationTest[MatchQ[{f[1], 2}, HoldPattern[{RepeatedNull[f[__], 0], x_.}]], True],

        (* A repeated pattern with a default can use fewer repetitions than the count.
           Workaround: repetitions of patterns with defaults get {0, Infinity}. *)
        VerificationTest[MatchQ[{f[1]}, HoldPattern[{Repeated[f[_ : 1], {2}] | PatternSequence[_, _]}]], True],

        (* Except in Alternatives matches sequences of any length.
           Workaround: an Alternatives that contains an Except gets {0, Infinity}. *)
        VerificationTest[MatchQ[{}, HoldPattern[{Except[1] | Repeated[_, 1]}]], True],

        (* IgnoringInactive matches one element alone, but sequences after another IgnoringInactive.
           Workaround: IgnoringInactive[p] gets the range of p, widened to include 1. *)
        VerificationTest[
          {MatchQ[{1, 2}, HoldPattern[{IgnoringInactive[__]}]],
           MatchQ[{1, 2, 3}, HoldPattern[{IgnoringInactive[_], IgnoringInactive[__]}]]},
          {False, True}],

        (* One-argument Optional matches one element directly in a list, but several inside Alternatives.
           Workaround: Optional[p] gets {0, Max[1, largest of p]}. *)
        VerificationTest[
          {MatchQ[{1, 2}, HoldPattern[{Optional[__]}]], MatchQ[{1, 2}, HoldPattern[{Optional[__] | 0}]]},
          {False, True}]
      }
    ,
      {}
    ]
  |>
|>
