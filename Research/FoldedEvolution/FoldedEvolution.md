# Folded Evolution

> **This is a draft.** The algorithm and the arguments in this note were written by an AI model (Claude) while it was
> implementing token deduplication in libSetReplace. The implementation was compared with multihistories generated
> without deduplication on several thousand systems (see [Checks](#checks)), but the arguments have not been reviewed by
> a human yet, and nothing here is machine-checked. The names of the options and of the example systems are the model's
> as well and may change.

## Introduction

There are two ways to record all possible evolutions of a [hypergraph substitution
system](/Documentation/Systems/HypergraphSubstitutionSystem.md), and each of them repeats something that the other one
does not.

The _global multiway system_ records states. If `n` events do not depend on each other, every subset of them can have
happened, so the evolution goes through `2^n` states, although there are only `n` events. The _local multiway system_
([note](/Research/LocalMultiwaySystem/LocalMultiwaySystem.md)), which is what a multihistory of a
`HypergraphSubstitutionSystem` is, does not have this problem. It records tokens (hyperedges) and events, each event
once, together with which tokens the event destroys and creates. The states are implicit: they are the sets of tokens
that can exist at the same time.

The local multiway system has the opposite problem. If the same hyperedge can be made in two ways, it is there as two
tokens, and everything that can happen to it is there twice. `n` choices in a row that each lead to the same result give
`2^n` copies of what follows. The global multiway system does not have this problem if states that are the same up to
the names of vertices are identified: however a state is reached, it is one state.

Here are the two effects in the smallest systems that I could find for them (they are defined
[below](#two-kinds-of-redundancy), `n` = 14, complete evolutions):

|                                           | Multihistory                 | Global multiway system        |
| ----------------------------------------- | ---------------------------- | ----------------------------- |
| `n` independent events                    | 28 tokens, 14 events         | 16,384 states, 114,688 events |
| `n` choices in a row with the same result | 32,795 tokens, 32,766 events | 15 states, 28 events          |
| both                                      | 98,327 tokens, 65,532 events | 32,767 states, 245,759 events |

Each representation removes one kind of redundancy, and a system that has both kinds makes both of them exponential.

[Token deduplication](/Research/TokenDeduplicationValidity/TokenDeduplicationValidity.md)
([#349](https://github.com/maxitg/SetReplace/issues/349)) is the idea to remove the second kind of redundancy from the
local multiway system: tokens that are the same hyperedge are merged, and the multihistory becomes a _folded_ one. The
previous note is about which merges are valid, and it merges tokens of a multihistory that was already generated, which
is exponentially large in the cases where merging is worth it. This note is about generating the folded multihistory
directly, deciding for every event when it is made whether its outputs are new tokens or tokens that already exist. For
the third row of the table the result has 71 tokens and 42 events, and is generated in a few milliseconds.

The results:

- **Two criteria that are checked when an event is made.** The outputs of an event are existing tokens if the event
  returns to a state that was there before, with nothing else changed ([the same context](#the-same-context), [earlier
  states](#earlier-states)), or if they are the same hyperedges as tokens of events that can never happen together with
  this one ([alternatives](#alternatives)). The first needs nothing new from the evolution. The second gives tokens
  several creators.
- **With several creators, whether tokens exist at the same time is a search.** The evolution has to know which tokens
  can be matched together. Without deduplication that is a comparison of two tables; with tokens that have several
  creators it is a search for a consistent choice of creators. Most of the work went into making this search fast enough
  ([details](#which-tokens-exist-together)): it is between 8 and 1,400 times faster than the first version in the
  examples [below](#time), and it is still what limits deep evolutions of rules with two or more inputs.
- **Time loops close by themselves.** If the state returns to an earlier one, the event that returns gets the earlier
  tokens as outputs, the multihistory becomes finite, and it describes all generations ([details](#time-loops)). Not all
  loops are found.
- **Where both representations are exponential, the folded multihistory can be polynomial.** There are families of
  systems where it is linear in the size of the initial state while the multihistory, the global multiway system and the
  prefix of the multihistory with cut-off events are all exponential or infinite ([details](#families)). There are also
  families where it loses.
- **It is checked against the evolution without deduplication.** For 3,781 systems the folded multihistory unfolds to
  exactly the multihistory that `GenerateMultihistory` makes without deduplication, and no merged vertices exist at the
  same time ([details](#checks)).

A caveat on how to read "the two kinds of redundancy are both removed". The folding merges tokens, not states, and it
can only merge hyperedges whose vertices never exist at the same time. It finds alternatives that make the same thing
and loops that return to the same thing. It does not identify states that are the same only up to a renaming of vertices
that all exist together: for a rule that permutes the vertices of one hyperedge the global multiway system has one
state, and the folded multihistory has one token for every permutation. And where a system has no independent events at
all, the global multiway system is about half the size of the folded multihistory in my measurements. So this is not a
representation that is always the smallest, it is the local multiway system with one more source of exponential growth
removed.

## Two kinds of redundancy

The examples use two helper functions: one that generates a multihistory, and one that counts its tokens and events.

```wl
In[] := generate[rules_, init_, options___] :=
          GenerateMultihistory[HypergraphSubstitutionSystem[rules], options][init];
        counts[multihistory_] :=
          Length /@ Normal /@ Lookup[Last[multihistory], {"Expressions", "EventInputs"}] - {0, 1};
```

### Independent events

Take a path of `n` hyperedges and a rule that marks a hyperedge by repeating its second vertex. Each hyperedge can be
marked once, and the events do not depend on each other:

```wl
In[] := path[n_] := Partition[Range[n + 1], 2, 1];
        Table[counts[generate[{{1, 2}} -> {{1, 2, 2}}, path[n]]], {n, 1, 6}]
Out[] = {{2, 1}, {4, 2}, {6, 3}, {8, 4}, {10, 5}, {12, 6}}
```

The multihistory has `2 n` tokens and `n` events. The global multiway system has a state for every set of hyperedges
that are marked, which is `2^n` states and `n 2^(n - 1)` events (16,384 and 114,688 for `n` = 14). Nothing can be
deduplicated here, and nothing needs to be.

### Alternatives that make the same thing

Now take a path of `n` hyperedges, each of them twice, and a head `{1}` at its first vertex. The rule moves the head
along a hyperedge and destroys the hyperedge:

```wl
In[] := ladder[n_] := Join[{{1}}, Catenate[{#, #} & /@ path[n]]];
        ladder[2]
Out[] = {{1}, {1, 2}, {1, 2}, {2, 3}, {2, 3}}
```

```wl
In[] := ladderRule = {{1}, {1, 2}} -> {{2}};
        TokenEventGraph[generate[ladderRule, ladder[2]], VertexLabels -> {_MultihistoryToken -> Row[{"Content"}]}]
```

<img src="Images/Ladder.png"
     width="520"
     alt='Out[] = Graph[...
       The initial tokens {1}, {1, 2}, {1, 2}, {2, 3} and {2, 3} are at the top.
       Two events each consume {1} and one of the tokens {1, 2}, and each creates its own token {2}.
       Each token {2} is consumed by two events, with either token {2, 3}, so there are four tokens {3}.
     ...]'>

At every step the head can take either copy of the hyperedge, and it arrives at the same vertex either way. The
multihistory has a separate head for every sequence of choices:

```wl
In[] := Table[counts[generate[ladderRule, ladder[n]]], {n, 1, 8}]
Out[] = {{5, 2}, {11, 6}, {21, 14}, {39, 30}, {73, 62}, {139, 126}, {269, 254}, {527, 510}}
```

That is `2^(n + 1) - 2` events. In the global multiway system the two choices give the same state up to the names of
vertices (the head has moved, and one copy of the hyperedge is left), so there are `n + 1` states and `2 n` events. With
token deduplication the multihistory has one head per vertex:

```wl
In[] := Table[counts[generate[ladderRule, ladder[n], TokenDeduplication -> "Alternatives"]], {n, 1, 8}]
Out[] = {{4, 2}, {7, 4}, {10, 6}, {13, 8}, {16, 10}, {19, 12}, {22, 14}, {25, 16}}
```

```wl
In[] := TokenEventGraph[generate[ladderRule, ladder[2], TokenDeduplication -> "Alternatives"],
          VertexLabels -> {_MultihistoryToken -> Row[{"Content"}]}]
```

<img src="Images/LadderFolded.png"
     width="300"
     alt='Out[] = Graph[...
       The same initial tokens.
       The two events that consume {1} create the same token {2}.
       The two events that consume {2} create the same token {3}.
     ...]'>

The token `{2}` has two creators. That is the price: it exists next to the first copy of `{1, 2}` if it was made by the
second event, and next to the second copy if it was made by the first one, and never next to both. Which tokens exist
together is no longer a property of the tokens alone.

### Both at once

To get both effects in one system, let the head leave something behind that changes independently of everything else: a
self-loop at the vertex it leaves, and a second rule that marks a self-loop once.

```wl
In[] := marksRules = {{{1}, {1, 2}} -> {{2}, {1, 1}}, {{1, 1}} -> {{1, 1, 1}}};
        Table[counts[generate[marksRules, ladder[n]]], {n, 1, 8}]
Out[] = {{9, 4}, {23, 12}, {49, 28}, {99, 60}, {197, 124}, {391, 252}, {777, 508}, {1547, 1020}}
```

```wl
In[] := Table[counts[generate[marksRules, ladder[n], TokenDeduplication -> "Alternatives"]], {n, 1, 8}]
Out[] = {{6, 3}, {11, 6}, {16, 9}, {21, 12}, {26, 15}, {31, 18}, {36, 21}, {41, 24}}
```

The multihistory has `2^(n + 2) - 4` events, because the self-loops are made again on every branch. The global multiway
system has `2^(n + 1) - 1` states, because every set of marked self-loops behind the head is a different state. The
folded multihistory has `5 n + 1` tokens and `3 n` events: the `2 n` hyperedges of the ladder, `n + 1` heads, `n`
self-loops and `n` marked self-loops; two moves of the head per step and one event per mark.

<img src="Images/LadderWithMarksSizes.png"
     width="520"
     alt='A plot of the sizes for n from 2 to 14 on a logarithmic scale.
       The multihistory (tokens and events) and the global multiway system (states and events) both grow
       exponentially, to 163,859 and 278,526 at n = 14.
       The folded multihistory grows linearly, to 113 at n = 14.'>

The unfolded multihistory can still be obtained from the folded one, and it is the same object that the evolution
without deduplication makes:

```wl
In[] := folded = generate[marksRules, ladder[5], TokenDeduplication -> "Alternatives"];
        Unfold[folded, 12] === generate[marksRules, ladder[5]]
Out[] = True
```

## Folded multihistories

A folded multihistory is a multihistory in which some tokens have been merged ([the previous
note](/Research/TokenDeduplicationValidity/TokenDeduplicationValidity.md) has the details). Its events are the events of
the multihistory with the same rule and the same merged inputs, also merged. So in a folded multihistory a token can be
created by several events, and an event can create a token that one of its own causes has destroyed, which makes a loop.

Merging hyperedges identifies their vertices. A folding is _valid_ if no two vertices that it identifies exist at the
same time in any state of any history. Then every state of the system is a set of tokens of the folded multihistory
exactly as before, the rules match in the same way, and `Unfold` gives the multihistory back, to any generation.

`Unfold` uses the tokens and the events of the folded multihistory for that, and one thing from the rules: which
vertices of the outputs of a rule are not in its inputs. The hyperedges do not say which vertices an event creates,
because a new vertex can have the name of a vertex of the inputs of its event, which no longer exists then. On the
triangle `{{1, 2}, {2, 3}, {3, 1}}` the rules `{{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}}` and
`{{1, 2}, {2, 3}} -> {{1, 2}, {2, 3}}` have the same folded multihistory (three tokens and three events, each of which
makes the two tokens that it destroys), and only the first rule creates vertices. With `"UniqueVertices" -> False`,
`Unfold` does not use the rules and keeps the names. Every state of the result is then a state of the multihistory up to
the names of its vertices, but a name no longer says whether two tokens that are never in one state have the same
vertex.

Three terms are used all the time below:

- A _history_ is a set of events that can all happen in one evolution: with every event it has the events that created
  the inputs of that event, and no token is destroyed by two of its events. The _smallest history_ of an event is the
  event with everything it depends on.
- A token _exists after_ a history if the history has an event that created it and no event that destroyed it. The
  tokens that exist after a history are a state of the system. Tokens _exist together_ if they all exist after one
  history. Only tokens that exist together can be matched by a rule.
- Two events are _alternatives_ if no history has both of them, for example because they destroy the same token, or
  because they depend on events that do.

## The evolution

### Without deduplication

libSetReplace generates a multihistory by repeating one step: take a match of a rule to tokens that exist together and
that have not been used with this rule yet, and make an event that destroys these tokens (they stay available to other
events) and creates new tokens for the outputs of the rule, with new vertices where the rule asks for them.

To know which tokens exist together, the library keeps for every event its _destroyer choices_: a table that says, for
every token that is destroyed in the smallest history of the event, which event destroys it. Two events can be in one
history exactly if their tables do not disagree about any token. Two tokens exist together exactly if the tables of
their creators do not disagree and neither table destroys the other token. Tokens that exist pairwise also exist all
together.

### The same context

This is the criterion of `TokenDeduplication -> "SameContext"`.

When an event `e` is about to be made, take the state right after the smallest history of its inputs and remove the
inputs from it. What is left is the _context_ `R` of the event: the tokens that are there next to its inputs. It can be
read off the destroyer choices. The state right after `e` is `R` together with the outputs of `e`.

Suppose that there are existing tokens `T` such that `R` together with `T` is the state after some history, and that the
outputs of `e` are `T` if the vertices that `e` creates are given the names of vertices of `T` that no token of `R` has
(different names for different vertices, and the other vertices are literally the same). Then `e` gets `T` as its
outputs and creates nothing. The tokens `T` keep the creators that they had; `e` is not recorded as one.

The candidates for `T` that are tried are the inputs of `e` itself, and the inputs and the outputs of the earlier events
that have exactly the same context (they are found by a hash of the context). This one criterion covers three
situations:

- `T` are the outputs of another event with the same inputs: two matches of one rule to the same hyperedges, or two
  rules with the same result.
- `T` are the outputs of an event with other inputs and the same context: two sequences of events that use up the same
  tokens and end with one event that makes the same thing. For example, with the rule `{{1, 2}, {2, 3}} -> {{1, 3}}` on
  a path, `{1, 4}` is made from `{1, 3}` and `{3, 4}`, and also from `{1, 2}` and `{2, 4}`.
- `T` are the inputs of `e` or of an earlier event: the state is back where it was. That is a time loop, see
  [below](#time-loops).

Why the evolution stays correct (my argument). The state after `e` in its smallest history is the earlier state `R` with
`T`, up to the names of vertices that are in no other token of the state, so everything that can happen after `e` can
happen after the earlier state, with the tokens of `R` being literally the same tokens in both. The same holds for a
larger history with `e`, because the events that it has in addition only use tokens of `R` and what follows them. So
with `e` the system reaches no state that it did not reach without `e`, every match with the tokens that `e` makes is a
match with `T` as it was made first, and the evolution finds that match because it knows when `T` exists from its first
creators. Nothing has to be recorded about `e` as a creator.

This is the cut-off criterion of McMillan for unfoldings of Petri nets (the state after the smallest history of an event
was reached before), restricted to states that only differ in the outputs of the one event. The restriction is what
makes it a comparison of a few tokens instead of whole states, and what allows merging tokens instead of cutting the
evolution off.

It needs the smallest history of the inputs to be unique, which it is as long as every token has one recorded creator.

### Alternatives

The criterion above does nothing for the ladder: the event that takes the first copy of `{1, 2}` has the second copy in
its context, and the other event has the first one. The contexts are different tokens, even though they are the same
hyperedges. The same happens whenever a branch ends with several events, or leaves something behind that the other
branch does not.

The second criterion, used by `TokenDeduplication -> "Alternatives"` in addition to the first, does not look at contexts
at all. An output of a new event `e` is an existing token `t` if

1. the two are the same hyperedge, after giving some vertices the same names,
2. `e` is an alternative of every creator of `t`, and
3. for every two different vertices that get the same name, the events that created the one are alternatives of the
   events that created the other.

Then `t` gets `e` as one more creator.

Why this is valid (my argument). By 2, no history has two creators of `t`, so `t` is never made twice in one history. By
3, the vertices that became one never exist in the same history, and so never at the same time. So every state of every
history is the same set of hyperedges as before, and what can happen next is determined by the state. Nothing has to be
the same around the tokens. In an experiment on multihistories without deduplication, all 717 sampled pairs of tokens
with the same contents that satisfy 2 and 3 were valid merges by the exact check of the previous note, and of 425 pairs
that satisfy 2 but not 3, 313 were not.

Here is the example that the issue is about. A hyperedge is split in two, in one of two ways that differ in how the
halves are marked, and the marks are removed one by one:

```wl
In[] := branchRules = {
          {{1, 2}} -> {{1, 3, 3}, {3, 2, 2}}, {{1, 2}} -> {{1, 3, 3, 3}, {3, 2, 2, 2}},
          {{1, 2, 2}} -> {{1, 2}}, {{1, 2, 2, 2}} -> {{1, 2}}};
        TokenEventGraph[generate[branchRules, {{1, 2}}, MaxGeneration -> 2, TokenDeduplication -> "Alternatives"],
          VertexLabels -> {_MultihistoryToken -> Row[{"Content"}]}]
```

<img src="Images/BranchesFolded.png"
     width="420"
     alt='Out[] = Graph[...
       {1, 2} is consumed by two events, which create {1, 3, 3} and {3, 2, 2}, and {1, 3, 3, 3} and {3, 2, 2, 2}.
       Each of these four tokens is consumed by one event.
       The events after {1, 3, 3} and {1, 3, 3, 3} both create {1, 3}.
       The events after {3, 2, 2} and {3, 2, 2, 2} both create {3, 2}.
     ...]'>

Without deduplication the two branches make `{1, 3}`, `{3, 2}` and `{1, 4}`, `{4, 2}`. The event that makes `{1, 4}` is
an alternative of the event that made `{1, 3}`, and the events that created the vertices 3 and 4 are the two events that
split `{1, 2}`, which are alternatives. So `{1, 4}` is the token `{1, 3}`, vertex 4 is renamed to 3 everywhere, and the
same happens to the other half. The first criterion finds none of this: the smallest history of the event that makes
`{1, 3}` leaves `{3, 2, 2}` next to it, and that of the other event leaves `{3, 2, 2, 2}`.

The multihistory then has as many tokens as one history has, instead of four times more every two generations:

```wl
In[] := Table[counts[generate[branchRules, {{1, 2}}, MaxGeneration -> g]], {g, 1, 8}]
Out[] = {{5, 2}, {9, 6}, {25, 14}, {41, 30}, {105, 62}, {169, 126}, {425, 254}, {681, 510}}
```

```wl
In[] := Table[
          counts[generate[branchRules, {{1, 2}}, MaxGeneration -> g, TokenDeduplication -> "Alternatives"]], {g, 1, 8}]
Out[] = {{5, 2}, {7, 6}, {15, 10}, {19, 18}, {35, 26}, {43, 42}, {75, 58}, {91, 90}}
```

How it is done in libSetReplace:

- The event is made first, without outputs, so that questions about it can be asked like about any other event.
- The candidates for an output are tokens of the same generation as the outputs, which no event has used yet: the ones
  with exactly the same vertices, and then up to 32 that have a vertex in common with the output at the same position,
  for which other vertices would have to be renamed.
- A vertex that the event creates gets the name of an existing vertex if all creators of that vertex are alternatives of
  the event. A vertex that already has a name is renamed in all tokens if the creators of the two vertices are pairwise
  alternatives. Vertices of the initial state take no part in this, because they exist in the history of every event.
- Only tokens of the same generation are merged this way. A token that is already an input of an event cannot get
  another creator, because what is known about the events after it would no longer be true (see
  [below](#which-tokens-exist-together)).

### Earlier states

With several creators, the smallest history of a token is not unique any more, so the context of the first criterion is
not defined for events after such tokens. For loops there is a replacement that does not need it.

Starting from the inputs of the new event `e`, go back: if an event is in every history after which the current tokens
exist (it is the only creator of one of them) and all its outputs are among the current tokens, replace its outputs with
its inputs. Every set of tokens that is reached this way was there instead of the inputs of `e`, with everything else
the same, in every history. If the outputs of `e` are such a set, with the vertices that `e` creates named as vertices
that no token has that can exist next to the inputs, `e` gets these tokens as outputs, as in the first criterion.

If one of the current tokens has several creators, which event was last depends on the history. Then every creator that
can be in a history after which the current tokens exist is tried separately, and a set of tokens counts as an earlier
state if it is reached whichever of them it was. (This last part was added while this note was being written.)

At most 16 earlier states are looked at for an event, and at most 64 more in the searches for separate creators.

### Which tokens exist together

Without deduplication, "can these events be in one history" is a comparison of two tables. With tokens that have several
creators, the table of an event can only have what does not depend on which creator made the tokens before it, and the
question becomes: is there a choice of one creator for every such token, such that no token is destroyed twice, and no
token that should exist at the end is destroyed? That is a search, and the evolution asks this question all the time:
for every pair of tokens that the matcher wants to match (tokens that exist pairwise do not necessarily exist all
together any more, so matches with three or more inputs are checked as a whole as well), and for every candidate of
every output (is the new event an alternative of this creator).

What is known stays known. A token only gets a new creator while it is not an input of any event. So the histories of an
event never change once the event exists, and neither does the answer to "are these two events alternatives".

The search, as it is now:

1. _Rules that need no search._ Two events are alternatives if their tables disagree about a token, or if some input of
   one of them only has creators that are alternatives of the other event (applied recursively). An event is never in a
   history after which a token exists if all its histories destroy the token, or all creators of the token are
   alternatives of it, or one of its inputs only has creators with that property. The rules are sound, but they do not
   find the alternatives for which the creators of several tokens have to be chosen together. In the largest example in
   which this was counted they answer nine out of ten questions (1.49 million questions about creators of candidates, of
   which 132 thousand were left for the search).
2. _A table of pairs of events_ with what the rules or a search found about them (alternatives, not alternatives, not
   shown by the rules), kept for the whole evolution.
3. _The search itself._ Its state is the set of events that have to be in the history, and for every token that needs a
   creator, the creators that are still possible. Adding an event removes the creators that are known alternatives of
   it. A token with one creator left gets that creator added to the history, and a token with none is a contradiction.
   When nothing more follows, the token with the fewest possible creators is chosen, and its creators are tried one by
   one.
4. _Causes._ Every event in the state, and every removed creator, carries the set of choices because of which it is
   there. A contradiction comes with the choices it depends on. If the last choice is not one of them, the search
   returns to the last choice that is (trying its other options would give the same contradiction). Otherwise the
   creator that was tried is recorded as impossible wherever the other causes hold, so that it is not tried again under
   different unrelated choices. A contradiction that only depends on two events means that the two are alternatives,
   which goes to the table.

Two things about the evolution make this cheaper:

- Events are made generation by generation, and tokens are only matched once all events of the earlier matches are made.
  So a token has all its creators and its final vertex names when it is matched, and it is matched once.
- The event is added before its outputs are chosen, so every question about a candidate is a question about a pair of
  events, and its answer is kept.

### Summary

For every match, in the order of generations:

1. If all inputs have a unique smallest history, and the outputs are existing tokens by [the same
   context](#the-same-context): make the event with these outputs.
2. (`"Alternatives"` only) Otherwise, if the outputs are an [earlier state](#earlier-states): make the event with these
   outputs.
3. (`"Alternatives"` only) Otherwise make the event, and for every output look for a token of the same generation that
   it can be by the [alternatives](#alternatives) criterion. That token gets the event as another creator. The outputs
   for which there is none are new tokens.

Without `"Alternatives"`, an event for which step 1 finds nothing creates new tokens for all its outputs.

Both settings need the evolution to make all matches (`MaxDestroyerEvents -> Infinity`, the default). `MaxEvents` counts
the events of the folded multihistory.

## Time loops

If the state of a system returns to an earlier one, the multihistory repeats forever. In a folded multihistory, the
event that returns gets the earlier tokens as its outputs, and nothing new follows from it. The simplest case is a rule
whose outputs are its inputs with one vertex replaced:

```wl
In[] := triangleRule = {{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}};
        folded = generate[triangleRule, {{1, 2}, {2, 3}, {3, 1}}, TokenDeduplication -> "SameContext"];
        Normal /@ KeyTake[Last[folded], {"Expressions", "EventInputs", "EventOutputs", "TerminationReason"}]
Out[] = <|"Expressions" -> {{1, 2}, {2, 3}, {3, 1}}, "EventInputs" -> {{}, {1, 2}, {3, 1}, {2, 3}},
          "EventOutputs" -> {{1, 2, 3}, {1, 2}, {3, 1}, {2, 3}}, "TerminationReason" -> "Complete"|>
```

No `MaxGeneration` was given, and the evolution ended by itself: three tokens and three events, each of which creates
the tokens that it destroys. Without deduplication the same system has 9, 27, 81, 243, 729 and 2,187 tokens up to
generations 1 to 6. The finite multihistory describes all of them:

```wl
In[] := AllGenerationsQ[folded]
Out[] = True
```

The condition for a loop of one event is local: the outputs can be the inputs if every vertex that is replaced is in no
other token of the state. If it is, the old vertex and the new one exist at the same time and cannot be the same vertex.
(On `{{1, 2}, {2, 3}, {2, 5}}` the same rule replaces vertex 2, which stays in the third hyperedge, and the event gets
new tokens.) If it is not, the old vertex cannot come back, the state is the previous state with one vertex renamed, and
the condition holds for every later round by itself.

Loops of several events are found by the same criteria. Here a hyperedge is split in two halves, in two ways as before,
and one more rule joins the halves again:

```wl
In[] := joinLoopRules = {
          {{1, 2}} -> {{1, 3, 3}, {3, 2, 2}}, {{1, 2}} -> {{1, 3, 3, 3}, {3, 2, 2, 2}},
          {{1, 2, 2}} -> {{1, 2, 1, 2}}, {{1, 2, 2, 2}} -> {{1, 2, 1, 2}},
          {{1, 2, 1, 2}, {2, 3, 2, 3}} -> {{1, 3}}};
        joinLoop = generate[joinLoopRules, {{1, 2}}, TokenDeduplication -> "Alternatives"];
        TokenEventGraph[joinLoop, VertexLabels -> {_MultihistoryToken -> Row[{"Content"}]}]
```

<img src="Images/JoinLoopFolded.png"
     width="420"
     alt='Out[] = Graph[...
       {1, 2} is consumed by two events, which create {1, 3, 3} and {3, 2, 2}, and {1, 3, 3, 3} and {3, 2, 2, 2}.
       The events after {1, 3, 3} and {1, 3, 3, 3} both create {1, 3, 1, 3}.
       The events after {3, 2, 2} and {3, 2, 2, 2} both create {3, 2, 3, 2}.
       One event consumes {1, 3, 1, 3} and {3, 2, 3, 2} and creates the initial token {1, 2}.
     ...]'>

The two halves have two creators each, so the last event has two smallest histories, with different events in them.
Going back from its inputs through either pair of creators arrives at the initial token, so the event gets the initial
token as its output. The multihistory has 7 tokens and 7 events for all generations (`AllGenerationsQ` gives `True`);
without deduplication it has 19, 63 and 151 tokens up to generations 4, 8 and 12, and with `"SameContext"` alone it has
9 tokens and 8 events.

Why loops need no bookkeeping. An event that closes a loop is not recorded as a creator of the tokens it returns,
although it does create them. That is correct because of what the two criteria guarantee: the state after the event was
already a state without it, with literally the same other tokens. So the loop adds no new states, every set of tokens
that exists together after going around the loop also exists together before, and the evolution already knows about it.

Which loops are closed. The systems:

1. _Triangle_: the rule and the initial state above. One event replaces a vertex that no other hyperedge has.
2. _Flip_: `{{1, 2}} -> {{2, 1}}` on `{{1, 2}}`.
3. _Two steps_: `{{1, 2}, {2, 3}} -> {{1, 3, 3}}`, `{{1, 3, 3}} -> {{1, 4}, {4, 3}}` on a triangle. The second event
   returns.
4. _Mark each, unmark both_: `{{1, 2}} -> {{1, 2, 2}}`, `{{1, 2, 2}, {2, 3, 3}} -> {{1, 2}, {2, 3}}` on
   `{{1, 2}, {2, 3}}`. Two independent events, then one that returns.
5. _Mark both, unmark each_: `{{1, 2}, {2, 3}} -> {{1, 4, 4}, {4, 3, 3}}`, `{{1, 2, 2}} -> {{1, 2}}` on
   `{{1, 2}, {2, 3}}`. One event, then two independent ones that return.
6. _Split and join_: the system above.
7. _Permutations_: `{{1, 2, 3}} -> {{2, 3, 1}}`, `{{1, 2, 3}} -> {{2, 1, 3}}` on `{{1, 2, 3}}`.
8. _Mark both, unmark both_: `{{1, 2}, {2, 3}} -> {{1, 2, 2}, {2, 3, 3}}`, `{{1, 2, 2}, {2, 3, 3}} -> {{1, 2}, {2, 3}}`
   on a cycle of 4 hyperedges. Every state of the loop is only reached by two independent events.
9. _Step_: `{{1, 2}} -> {{2, 3}}` on `{{1, 2}}`.
10. _Walker_: `{{1}, {1, 2}} -> {{2}, {1, 2}}` on `{{1}, {1, 2}, {2, 1}}`.

The numbers are tokens and events. Without deduplication they are for 12 generations; "finite" means that the evolution
ended by itself.

| System                    | No deduplication      | `"SameContext"`        | `"Alternatives"`       |
| ------------------------- | --------------------- | ---------------------- | ---------------------- |
| 1. Triangle               | 1,594,323 and 797,160 | 3 and 3, finite        | 3 and 3, finite        |
| 2. Flip                   | 13 and 12             | 2 and 2, finite        | 2 and 2, finite        |
| 3. Two steps              | 3,279 and 2,184       | 6 and 6, finite        | 6 and 6, finite        |
| 4. Mark each, unmark both | 26 and 18             | 8 and 6, finite        | 4 and 3, finite        |
| 5. Mark both, unmark each | 26 and 18             | 6 and 4, finite        | 6 and 4, finite        |
| 6. Split and join         | 151 and 120           | 9 and 8, finite        | 7 and 7, finite        |
| 7. Permutations           | 8,191 and 8,190       | 6 and 12, finite       | 6 and 12, finite       |
| 8. Mark both, unmark both | more than 16,000      | 100 and 92, not finite | 52 and 288, not finite |
| 9. Step                   | 13 and 12             | not folded             | not folded             |
| 10. Walker                | 27 and 12             | not folded             | not folded             |

What is not closed, and why:

- _Loops that only close through several events at once._ If the state is only back after two independent events, the
  state after either of them alone is new. Giving one of them an earlier token as its output then does add a state, in
  which that token exists next to tokens that it did not exist with before, and the event would have to be recorded as a
  creator of a token that it itself depends on. The search for histories assumes that there are no such cycles. If one
  of the events that the loop needs is alone the last one at some point of the loop, the loop is still closed there, one
  round later (system 5). If no state of the loop is reached by a single last event (system 8), it is not closed at all,
  although a valid folding with 8 tokens and 8 events exists (`DeduplicateTokens` accepts it for all generations).
- _Tokens that a rule keeps._ The walker rule consumes `{1, 2}` and creates it again. Merging the new one with the old
  one is the same problem: the token would exist next to the new position of the walker, which was created by an event
  that destroyed it. In the theory of Petri nets this is a read arc, and nets with read arcs have their own theory of
  unfoldings.
- _Vertices that would have to be renamed afterwards._ After `{{1, 2}} -> {{2, 3}}` has happened twice, the state
  `{{3, 4}}` could be the initial state `{{1, 2}}`, because 1 and 3 never exist together and neither do 2 and 4. But
  vertex 3 was created one event earlier, and an event can only name the vertices it creates itself. The search of the
  previous note finds this folding (2 tokens, 2 events).
- _States that are the same only by a symmetry._ The rule that permutes the vertices of a hyperedge returns to a state
  that is the initial one up to a permutation of vertices that all exist, so nothing can be renamed. The loop closes
  when the state is literally the same again, after as many events as the order of the permutation, and the folded
  multihistory has all `n!` arrangements of an `n`-vertex hyperedge. The global multiway system and the prefix with
  cut-off events need one state and two events.
- _A merge can prevent a loop._ In `{{1}, {1, 2}} -> {{1, 2, 2}}`, `{{1, 2, 2}} -> {{1}, {1, 2}}` on
  `{{1}, {1}, {1, 2}}` the marked hyperedge can be made with either copy of `{1}`. The two events are alternatives, so
  `"Alternatives"` merges their outputs. But removing the mark returns the copy of `{1}` that was used, which is a
  different token in the two cases, so the event that removes the mark of the merged token cannot return either of them.
  `"SameContext"` does not merge, closes both loops and ends with 5 tokens and 4 events; `"Alternatives"` ends with 10
  tokens and 10 events. The merges are made greedily, and the best order is not known.

## Measurements

### Checks

The folded multihistories were compared with the multihistories that the same systems give without deduplication:

- 2,800 random systems of seven kinds (random rules; several rules with the same input; two branches that end with
  several events; the same with one more rule that matches half-finished branches; rules whose output is the input with
  vertices replaced; a rule to an intermediate state and a rule back; mixtures), up to 6 generations and 2,000 tokens
  each. For every one of them `Unfold` of the folded multihistory is the multihistory without deduplication, index for
  index, and no two vertices that were merged exist at the same time. In total 365,782 tokens without deduplication,
  241,291 with `"SameContext"` and 168,063 with `"Alternatives"`, which has fewer tokens than `"SameContext"` in 838
  systems and more in 15.
- `Unfold` was run on the same 2,800 systems in both of its ways. By default it reads from the rules which vertices of
  their outputs are new, and that is the comparison above. With `"UniqueVertices" -> False` it reads nothing from the
  rules: the tokens and the events are those of the multihistory without deduplication in every system, no vertex of
  that multihistory gets two names, the hyperedges are literally the same in 1,702 systems with `"SameContext"` and in
  1,293 with `"Alternatives"`, and `Unfold` of the result is the multihistory without deduplication in every system.
- 600 more systems with loops were also checked with the exact check for all generations of the previous note, for the
  folded multihistories of at most 60 tokens: 379 valid, none invalid, 1 timed out and 2 undecided.
- 381 systems of an earlier experiment (named rules and random rules with two inputs): the same two checks, no failures.
  431,657 tokens without deduplication, 48,040 with `"Alternatives"`.
- Every answer of the search for histories was compared with an exhaustive search on seven systems (68,746 answers), and
  every pair of alternatives that the search learned was checked the same way: no differences.

Random systems found two real bugs on the way (an event that was asked about before it existed, and a cache written from
several threads of the matcher), so the checks do have teeth. They do not replace a proof.

### Families

The sizes of four objects on families of systems with a size `n`: the multihistory, its prefix with cut-off events (an
event is a cut-off if the state after its smallest history is, up to the names of vertices, the state after a smaller
history; nothing is made after a cut-off), the global multiway system with states identified up to the names of
vertices, and the multihistory folded with `"Alternatives"`. The first and the last are made by libSetReplace. The other
two are made by programs that are not part of the package (the global multiway system was also checked against the
hypergraph rewriting engine of the Wolfram Institute, which gives the same numbers of states and events). The formulas
are read off the measured rows, they are not proved.

The families:

1. _Independent events_, _ladder_ and _ladder with marks_: the three systems of [the first
   section](#two-kinds-of-redundancy).
2. _Ladders_: `n` ladders of `n` steps each that end at one vertex, each with its own head.
3. _Two kinds_: the ladder with a `{i, i + 1}` and a `{i, i + 1, i + 1}` at every step instead of two equal hyperedges,
   and the rules `{{1}, {1, 2}} -> {{2}}` and `{{1}, {1, 2, 2}} -> {{2}}`.
4. _Flips_: `{{1, 2}} -> {{2, 1}}` on a path of `n` hyperedges.
5. _Split and join_: the system of [Time loops](#time-loops) on `n` hyperedges that are kept apart by hyperedges that no
   rule matches.
6. _Permutations_: two rules that permute the vertices of one hyperedge with `n` vertices, a cycle of all of them and a
   swap of the first two.
7. _Walker_: `{{1}, {1, 2}} -> {{2}, {1, 2}}` on a cycle of `n` hyperedges.

| Family             | Multihistory, events | Prefix, events | Global, states     | Folded, tokens and events |
| ------------------ | -------------------- | -------------- | ------------------ | ------------------------- |
| Independent events | `n`                  | `n`            | `2^n`              | `2 n` and `n`             |
| Ladder             | `2^(n + 1) - 2`      | the same       | `n + 1`            | `3 n + 1` and `2 n`       |
| Ladder with marks  | `2^(n + 2) - 4`      | the same       | `2^(n + 1) - 1`    | `5 n + 1` and `3 n`       |
| Ladders            | `n (2^(n + 1) - 2)`  | the same       | `Binomial[2 n, n]` | `n (3 n + 1)` and `2 n^2` |
| Two kinds          | `2^(n + 1) - 2`      | the same       | `2^(n + 1) - 1`    | `3 n + 1` and `2 n`       |
| Flips              | infinite             | `2 n`          | about `2^(n - 1)`  | `2 n` and `2 n`           |
| Split and join     | infinite             | `8 n`          | `8^n`              | `8 n - 1` and `7 n`       |
| Permutations       | infinite             | 2              | 1                  | `n!` and `2 n!`           |
| Walker             | infinite             | 1              | 1                  | not finite                |

"The same" means that no event is a cut-off. The flips have exactly `(2^n + 2^(n / 2)) / 2` states for even `n`, because
a path is the same as its mirror image. For the walker a valid folding with `2 n` tokens and `n` events exists, and the
evolution does not find it.

The largest measured sizes: the ladder with marks at `n` = 14 has 98,327 tokens in the multihistory, 32,767 states in
the global multiway system and 71 tokens in the folded multihistory; the `n` ladders at `n` = 8 have 4,216 tokens,
12,870 states and 200 tokens; the hyperedges that are split and joined have 262,144 states and 47 tokens at `n` = 6.

What the table says:

- Where the alternatives leave the same thing behind (the ladder), the global multiway system and the folded
  multihistory are both small, and the multihistory is exponential. McMillan's criterion does not help: the two
  alternatives have histories of the same size, so neither is a cut-off of the other. (Total orders on histories that
  fix this are known for Petri nets, but I do not know one that works for states up to the names of vertices.)
- Where the alternatives leave different things behind (the two kinds of hyperedges), no two states are the same, so
  identifying states does not help either, and only the folded multihistory is small. The head is the same token
  whichever hyperedge was destroyed.
- Where there are independent events as well, the global multiway system is exponential for that reason alone.
- Loops multiply with independent parts in the global multiway system (`n` hyperedges that each flip between two states
  have `2^n` joint states) and add up in the folded multihistory.
- Where states repeat only up to a symmetry, the folded multihistory pays the order of the symmetry, and the other two
  do not.

For rules that create no vertices there is a bound in the folding's favor: if no state has two equal hyperedges, all
tokens that are the same hyperedge can be merged, so there is a valid folding with at most as many tokens as there are
different hyperedges over the vertices of the initial state, which is polynomial in the size of the initial state for
fixed rules. (The evolution does not always find that folding, as the walker shows.) Whether there are fixed rules that
create vertices, for which every valid folding is exponentially larger than the global multiway system, is open.

### Random rules

The families are chosen to show the effects. On rules chosen at random the picture is less dramatic:

- Of the random systems in the checks above, something is deduplicated in most systems that were built to have
  alternatives or loops and in 54 of the 400 with plain random rules. Many random rules have nothing to deduplicate in
  the first few generations.
- Compared with the global multiway system on 278 random systems of several classes of rule signatures, with evolutions
  bounded by generations: the states and events of the global multiway system are 1.7 to 3 times the tokens and events
  of the folded multihistory in the median, and the hyperedges that an implementation of the global multiway system has
  to store are 11 or more times the tokens of the folded multihistory. In the 49 of these systems that end by
  themselves, the global multiway system is slightly smaller in states and events (0.9 times the folded multihistory in
  the median, from 0.5 to 3.8).
- A caution about such comparisons. A bound on the number of events of a history is not the same evolution for the two:
  the multihistory with all events that have at most `k` events in their history also contains the combinations of such
  events, and the global multiway system `k` steps deep does not. In 108 of the 278 systems the multihistory holds more
  states than the global multiway system under this bound (2 times more in the median where it could be counted, up to
  38 times). A bound on generations gives the same states in both.
- One rule that changes the number of hyperedges never has cut-off events (0 of 420 random systems): a larger state is
  not an earlier state.

### Time

Times of libSetReplace alone, in seconds, one run each on an Apple silicon laptop. The systems:

1. _Split_: `branchRules` above from `{{1, 2}}`.
2. _22 -> 32_: `{{1, 2}, {3, 2}} -> {{1, 3}, {2, 3}, {4, 3}}` from `{{1, 2}, {3, 2}}`.
3. _22 -> 42_: `{{1, 2}, {1, 3}} -> {{1, 3}, {1, 4}, {2, 4}, {3, 4}}` from `{{1, 2}, {1, 3}}`.
4. _Tree_: `{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}}` from `{{1, 2}, {1, 3}}`.
5. _23 -> 33_: `{{1, 2, 3}, {2, 4, 5}} -> {{5, 6, 1}, {6, 4, 2}, {4, 5, 3}}` from `{{1, 2, 3}, {2, 4, 5}}`.

"Unfolded" is the evolution without deduplication. "First" is the first implementation of the search for histories,
before the rules, the table of pairs and the causes, and "now" is the current one. Empty cells were not run.

| System   | Generation | Events  | Tokens  | Unfolded tokens | Unfolded | First    | Now   |
| -------- | ---------- | ------- | ------- | --------------- | -------- | -------- | ----- |
| Split    | 18         | 3,066   | 3,067   | 699,049         | 26.7     | 0.134    | 0.017 |
|          | 30         | 196,602 | 196,603 |                 |          |          | 1.4   |
| 22 -> 32 | 5          | 606     | 190     | 16,244          | 0.138    | 1.08     | 0.011 |
|          | 6          | 2,308   | 607     | 227,060         | 5.50     | 155      | 0.108 |
|          | 7          | 10,460  | 2,424   |                 |          |          | 3.1   |
|          | 8          | 63,204  | 13,735  |                 |          |          | 1,737 |
| 22 -> 42 | 6          | 2,186   | 668     | 1,912,442       | 3.70     | 88.4     | 0.197 |
|          | 7          | 20,068  | 12,901  |                 |          |          | 32.6  |
| Tree     | 13         | 182     | 223     | 49,148          | 58.8     | 1.63     | 0.006 |
|          | 40         | 1,640   | 1,762   |                 |          |          | 0.33  |
| 23 -> 33 | 7          | 33,243  | 46,553  | 117,050         | 1.19     | over 150 | 8.9   |

- Rules with one input need no search, and the time follows the number of events that are left.
- Rules with two inputs are much faster than without deduplication while the tokens have few creators, and then the
  search takes over. In 22 -> 32 at generation 8 the tokens with several creators have 20 of them on average and one has
  502, single searches try up to a million creators, and the time per event goes from 0.3 ms to 30 ms. This is the limit
  of the search as it is.
- Where little is deduplicated (23 -> 33: 117,050 to 46,553 tokens), deduplication costs more than it saves: 7 times
  slower than without it.
- The table of pairs of events is quadratic in the number of events in the worst case (about 300 MB for 23 -> 33 at
  generation 7).
- With `"SameContext"` alone there is no search. When it finds nothing, it costs up to about 20% of the time of the
  evolution (one context per event), and when it finds loops or alternatives that end with one event, the time follows
  the events that are left: the triangle above takes 18 seconds for 12 generations without deduplication and under a
  millisecond with it.

## Limits and open questions

- The arguments above are mine, and the evidence for them is the checks. A proof that the three criteria keep the
  folding valid, and that the evolution on the folded tokens finds all matches, is not written.
- Loops that close through several independent events, tokens that a rule keeps, and vertices that would have to be
  renamed after they were created (see [Time loops](#time-loops)). The first two need the evolution to work with a token
  that is created again by something that depends on it, which the search for histories cannot represent.
- Tokens are only merged with tokens of the same generation. Alternatives of different lengths that make the same thing
  are only found if the same-context criterion or going back applies.
- The merges are greedy: the first candidate that passes is taken, and a merge can exclude a better one later.
- The search for histories is the bottleneck for rules with two or more inputs. What it learns is limited to pairs of
  events.
- The candidates per output (32), the earlier states per event (16) and the depth of the rules that show alternatives
  (512 events) are capped, and I did not measure how much the caps lose.
- Whether a system with a finite global multiway system always has a finite valid folding, and how much larger than the
  global multiway system the smallest valid folding can be for fixed rules.
- How a bound on the size of a history (rather than on generations) can be imposed on a folded evolution without a
  search.

## Related work

This is not a survey, and the summaries of the papers were collected by the model, not checked by a human.

- Unfoldings of Petri nets and their finite prefixes with cut-off events: McMillan, "Using unfoldings to avoid the state
  explosion problem in the verification of asynchronous circuits" (1992); Esparza, Römer and Vogler, ["An improvement of
  McMillan's unfolding algorithm"](https://archive.model.in.tum.de/um/bibdb/esparza/erv-unf-fmsd.pdf), which has the
  total orders mentioned above and the family that the ladder is modeled on. A multihistory is an unfolding in this
  sense, and the same-context criterion is a restricted cut-off criterion.
- Unfoldings of graph grammars with cut-offs up to isomorphism: Baldan, Corradini and König, ["Verifying finite-state
  graph grammars: an unfolding-based approach"](https://www.math.unipd.it/~baldan/Papers-pdf/GGFinPref.pdf) (2004).
- Merged processes: Khomenko, Kondratyev, Koutny and Vogler, ["Merged processes: a new condensed representation of Petri
  net behaviour"](https://www.cs.ncl.ac.uk/publications/trs/papers/884.pdf) (2005). This is the closest published
  structure to a folded multihistory that I know of: conditions of an unfolding with the same label and the same depth
  of occurrence are fused, and the question which sets of events are a run becomes a search there as well. It is defined
  for Petri nets, where tokens have no vertices to rename.
- Nets with read arcs (contextual nets) and their unfoldings, which is where tokens that a rule keeps would lead:
  Baldan, Corradini, König and Schwoon, "Efficient unfolding of contextual Petri nets" (2012).
