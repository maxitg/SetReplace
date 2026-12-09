# Token Deduplication Validity

> **This is a draft.** The proofs in this note were written by an AI model (Claude) while it was implementing token
> deduplication. They were read adversarially by a second model, and the resulting algorithm was compared with generated
> multihistories (see [Checks](#checks)), but they have not been reviewed by a human yet, and nothing here is
> machine-checked.

## Introduction

The multihistory of a [hypergraph substitution system](/Documentation/Systems/HypergraphSubstitutionSystem.md) contains
every event the rules can make on every branch, so it grows very quickly. Much of it is repetition: the same hyperedges
are created again and again in different ways, and whatever can happen to one copy can happen to the others. _Token
deduplication_ ([#349](https://github.com/maxitg/SetReplace/issues/349), see also the last section of the [local
multiway system note](/Research/LocalMultiwaySystem/LocalMultiwaySystem.md#future-research)) merges such tokens. Events
that get the same inputs are then merged as well, together with their outputs, and so on, and the multihistory folds
into a smaller object, sometimes into a finite one that describes all generations.

Not every merge makes sense. Merging two hyperedges identifies their vertices, and if two vertices that exist at the
same time become one, different hyperedges of a state become equal, and the rules match differently: the folded
multihistory no longer describes the system. A deduplication is _valid_ if this never happens.

There is a catch. We only ever generate finitely many generations, and validity depends on all of them. A deduplication
that is valid in the generations we have can stop being valid when the multihistory is continued, because the merging
propagates into the events that have not been generated yet. This note is about the following question:

> Given the first N generations of a multihistory and a deduplication of its tokens, does the deduplication stay valid
> however far the multihistory is continued?

The answers are:

- **It is decidable.** The folded first N generations are a finite Petri net, the rest of the folded multihistory is
  attached to it without any further merging, and a violation, if there is one, is one of two kinds, each of which is a
  coverability question about a finite Petri net ([the structure](#the-folded-multihistory), [the two
  kinds](#where-a-violation-can-be), [the reduction](#reduction-to-coverability)).
- **Generating a few more generations does not decide it.** For every k there are deduplications that become invalid
  only k generations later, the delay can be exponential and doubly exponential in the size of the rules, and long
  delays occur in randomly chosen rules: one deduplication of a multihistory with 5 tokens only becomes invalid when the
  multihistory has 90,611 tokens. There is a computable bound on the delay, but it is far too large to be useful
  ([details](#how-many-generations-are-needed)).
- **It is EXPSPACE-hard**, because Petri net coverability reduces to it ([details](#hardness)).
- **It is implemented.** `DeduplicateTokens`, `TokenDeduplicationGraph` and `MaximalTokenDeduplications` check
  deduplications for all generations by default, which takes milliseconds for multihistories with dozens of tokens
  ([details](#implementation)).

## Deduplication

### Examples

Consider a rule that replaces the middle vertex of a path of two edges, and start it from a triangle:

```wl
In[] := triangleSystem = HypergraphSubstitutionSystem[{{1, 2}, {2, 3}} -> {{1, 4}, {4, 3}}];
        triangle = GenerateMultihistory[triangleSystem, MaxGeneration -> 1] @ {{1, 2}, {2, 3}, {3, 1}};
        TokenEventGraph[triangle, VertexLabels -> {_MultihistoryToken -> Row[{"Content"}]}]
```

<img src="Images/Triangle.png"
     width="420"
     alt='Out[] = Graph[...
       The initial tokens {1, 2}, {2, 3} and {3, 1} are at the top.
       Three events each consume two of them and create {1, 4} and {4, 3}, {3, 5} and {5, 2}, {2, 6} and {6, 1}.
     ...]'>

Tokens are shown as circles and events as orange disks. Each of the three events replaces one vertex of the triangle.
The multihistory has 3, 9, 27, 81, 243 and 729 tokens up to generations 0 to 5, and yet every state of this system is a
triangle. If we declare that the hyperedges `{1, 4}` and `{5, 2}` are the hyperedge `{1, 2}` (these are tokens 1, 4 and
7), and treat the other two sides in the same way, the entire multihistory folds into three tokens and three events:

```wl
In[] := folded = DeduplicateTokens[triangle, {{1, 4, 7}, {2, 5, 8}, {3, 6, 9}}];
        TokenEventGraph[folded, VertexLabels -> {_MultihistoryToken -> Row[{"Content"}]}]
```

<img src="Images/TriangleFolded.png"
     width="300"
     alt='Out[] = Graph[...
       Three tokens {1, 2}, {2, 3} and {3, 1} and three events.
       Each event consumes two of the tokens and creates the same two tokens.
     ...]'>

Merging `{1, 2}`, `{1, 4}` and `{5, 2}` position by position identifies vertices 2 and 4, and vertices 1 and 5. That is
harmless here: vertex 5 is created by the event that consumes both hyperedges with vertex 1, so no state has both of
them. The folded multihistory describes all generations. No matches of the rule are missing in it, which is what
`AllGenerationsQ` checks, and `Unfold` can produce any number of generations from it:

```wl
In[] := AllGenerationsQ[folded]
Out[] = True

In[] := Unfold[folded, 5] === GenerateMultihistory[triangleSystem, MaxGeneration -> 5] @ {{1, 2}, {2, 3}, {3, 1}}
Out[] = True
```

Now consider a rule that keeps a unary hyperedge and attaches a self-loop to a new vertex every time:

```wl
In[] := growthSystem = HypergraphSubstitutionSystem[{{1}} -> {{1}, {2, 2}}];
        growth = GenerateMultihistory[growthSystem, MaxGeneration -> 2] @ {{1}};
        TokenEventGraph[growth, VertexLabels -> {_MultihistoryToken -> Row[{"Content"}]}]
```

<img src="Images/Growth.png"
     width="160"
     alt='Out[] = Graph[...
       The initial token {1} is consumed by an event that creates {1} and {2, 2}.
       That {1} is consumed by a second event that creates {1} and {3, 3}.
     ...]'>

It is tempting to merge the first two tokens `{1}` into a loop. But then the two events are merged as well, because they
have the same rule and the same input, and so are their outputs `{2, 2}` and `{3, 3}`. These two hyperedges exist at the
same time, in the state `{{1}, {2, 2}, {3, 3}}`, and after the merge they would be the same hyperedge:

```wl
In[] := DeduplicateTokens[growth, 1, 2]
```

```text
DeduplicateTokens::coexistingMergedVertices: The deduplication in DeduplicateTokens[...] is not valid, because it
  merges different vertices that exist at the same time. Hyperedges {2, 2} and {3, 3} of the unfolding become {2, 2}
  and {2, 2}.
```

The same merge looks fine if only one generation is generated. There is only one event then, the tokens are `{1}`, `{1}`
and `{2, 2}`, and merging the first two does not identify any vertices. With `"AllGenerations" -> False`,
`DeduplicateTokens` makes the merge and returns a loop, a single event that consumes `{1}` and creates `{1}` and
`{2, 2}`. By default it does not, and it says what is going to happen:

```wl
In[] := DeduplicateTokens[GenerateMultihistory[growthSystem, MaxGeneration -> 1] @ {{1}}, 1, 2]
```

```text
DeduplicateTokens::notValidForAllGenerations: The deduplication in DeduplicateTokens[...] is valid up to generation 1,
  but not for all generations, because the event with inputs {{1}} and outputs {{1}, {2, 2}} can create vertex 2 while
  hyperedge {2, 2} with another vertex that has this name still exists. "AllGenerations" -> False allows such
  deduplications.
```

Here the violation is one generation away, and generating that generation would have been enough to see it. The rest of
this note is about finding it in general.

### Definitions

A _rule_ r = (L_r -> R_r) has a nonempty list L_r of input hyperedges and a list R_r of output hyperedges, both made of
pattern variables. The variables of R_r that do not occur in L_r are _created_. A sequence of different tokens (s_1,
..., s_k) _matches_ r if the variables of L_r can be assigned vertices so that L_r[i] becomes the hyperedge of s_i for
all i. Different variables can be assigned the same vertex.

The _multihistory_ H consists of tokens, which are instances of hyperedges, and events. The initial tokens are the
outputs of a formal initial event of generation 0. Whenever a sequence of different tokens that can all be present in
one state matches a rule r, H has exactly one event with this rule and these inputs. Its outputs are new tokens, one for
each hyperedge of R_r, in which every created variable is a vertex that is new for this event. Tokens are never removed,
so H contains all histories of the system. The generation of an event is 1 plus the largest generation of its inputs,
the generation of a token is the generation of the event that created it, and H_N is the part of H with generations at
most N. H_N is what `GenerateMultihistory` yields with `MaxGeneration -> N` and no other limits, and H is infinite in
general.

We use the terminology of Petri net unfoldings (Nielsen, Plotkin and Winskel, 1981; Engelfriet, 1991), with the
corresponding _SetReplace_ terms in parentheses. A _configuration_ is a finite set of events that contains the initial
event, contains the creators of the inputs of each of its events, and has no two events that consume the same token. It
is the set of events of a single history, and its _cut_, the tokens created and not consumed by its events, is the state
that history reaches. An event e _precedes_ e′, written e < e′, if every configuration with e′ contains e (they are
timelike-separated). Two events are _in conflict_ if no configuration contains both (branchlike-separated), for example,
if they consume the same token. Two different events are _concurrent_ if neither precedes the other and they are not in
conflict (spacelike-separated). Two different tokens are concurrent if some cut contains both. The inputs of an event
are pairwise concurrent, and the outputs of two concurrent events are pairwise concurrent.

Two vertices _co-exist_ if they occur in the same token or in two concurrent tokens, that is, if some state of the
system has both.

A _deduplication_ is a set D of pairs of tokens of H_N whose hyperedges have the same length. (`DeduplicateTokens` takes
lists of tokens, and does not merge hyperedges of different lengths.) Its _closure_ ≈ is the smallest equivalence
relation on the tokens and on the events of H that contains D and has the following property: if two events e and e′
have the same rule, and their i-th inputs are equivalent for all i, then e ≈ e′, and their j-th outputs are equivalent
for all j. The closure identifies vertices: ≡ is the smallest equivalence relation on vertices in which the vertices at
the same position of two equivalent tokens are equivalent. The deduplication is _valid_ if no two different equivalent
vertices co-exist.

If a deduplication is valid, equivalent vertices can be given the same name, and every state of the system is still a
hypergraph in which different vertices have different names. The rules then match merged tokens exactly as they match
the original ones. The same definitions inside H_N give the closure in H_N and validity _up to generation N_, which is
what `DeduplicateTokens` checks with `"AllGenerations" -> False`.

**The problem.** Given the rules, the initial state, N and a deduplication D of the tokens of H_N, is D valid in H?

Validity up to generation N is a finite check, so from now on we assume that D is valid up to generation N.

## The Folded Multihistory

A deduplication does not have to fold the multihistory into something finite to be valid. The following rule makes a
binary tree. `MaximalTokenDeduplications` finds that the best that can be done with the 8 tokens of its first generation
is to merge three pairs of them, and here is the same deduplication applied to two generations:

```wl
In[] := treeSystem = HypergraphSubstitutionSystem[{{1, 2}, {1, 3}} -> {{1, 2}, {1, 4}, {3, 4}}];
        MaximalTokenDeduplications[GenerateMultihistory[treeSystem, MaxGeneration -> 1] @ {{1, 2}, {1, 3}}]
Out[] = {{{1, 3}, {2, 6}, {4, 7}}}

In[] := tree = GenerateMultihistory[treeSystem, MaxGeneration -> 2] @ {{1, 2}, {1, 3}};
        TokenEventGraph[
          DeduplicateTokens[tree, {{1, 3}, {2, 6}, {4, 7}}],
          VertexLabels -> {_MultihistoryToken -> Row[{"Content"}]}]
```

<img src="Images/TreeFolded2.png"
     width="600"
     alt='Out[] = Graph[...
       Two events at the top consume {1, 2} and {1, 3} in the two possible orders.
       Each returns one of its inputs and creates {1, 4}, and one creates {3, 4} and the other {2, 4}.
       Four events at the bottom consume {1, 4} together with {1, 2} or {1, 3} and create three new tokens each.
     ...]'>

The two events of the first generation, at the top, now create one of their own inputs and share the output `{1, 4}`.
The four events of the second generation consume merged tokens, but they are not merged with anything, and their outputs
are new tokens, although some of them have the same contents as the tokens at the top. Later generations add more such
events below. This folded multihistory is valid for all generations, but `AllGenerationsQ` is `False` for it: it does
not describe all generations by itself, because it keeps growing.

This picture is general: the folded multihistory is the finite folded H_N, and everything else is attached to it without
any further merging.

Let Q_N be the folded H_N, that is, H_N with the tokens and the events that are equivalent in H_N merged. It is finite,
and we read it as a Petri net. Its _places_ P_N are the classes of tokens. Its _transitions_ T_N are the classes of
events of generations 1 to N, each with a rule, a sequence of input places and a sequence of output places. Its _initial
marking_ M_0 counts the initial tokens in every place. Let V_N be the set of classes of vertices of H_N, which we call
_names_. Every place has a _label_, its hyperedge with the vertices replaced by their names.

Define a map π on all tokens and events of H by recursion on the generation:

- a token or an event of generation at most N is mapped to its class in Q_N;
- an event e of a later generation with rule r, whose inputs are mapped to (x_1, ..., x_k), is mapped to the transition
  of T_N with rule r and input places (x_1, ..., x_k) if there is one (there is at most one, because events with the
  same rule and equivalent inputs are equivalent), and otherwise to the formal term ⟨r; x_1, ..., x_k⟩;
- the j-th output of e is mapped to the j-th output place of that transition, or to the term ⟨π(e), j⟩.

We call a place or a transition _old_ if it belongs to Q_N, and _new_ if it is a term. The vertices of H get names along
the same recursion: a vertex created by an event with an old image gets the name that the transition has at the
positions of the created variable in its outputs, and the j-th vertex created by an event with a new image s gets the
new name ⟨s, j⟩. The labels of new places are computed by the rule from the labels of the inputs.

**Lemma 1.** Two tokens or two events x and y of H are equivalent if and only if π(x) = π(y). Two vertices are
equivalent if and only if they have the same name. The names of the vertices of a token are the label of its place. In
particular, the closure restricted to H_N is the closure in H_N.

_Proof._ The relation π(x) = π(y) is an equivalence that contains D and has the property that defines the closure, so it
contains ≈. Conversely, by induction on the generation, all tokens mapped to an old place are equivalent to its members
in H_N (a later token mapped there is the j-th output of an event whose inputs are, by induction, equivalent to the
inputs of an old member of the same transition), and two tokens mapped to the same term are the same output of two
events with the same rule and, by induction, equivalent inputs. For the names: by induction every position of an output
has the name computed from the position of the input it is copied from, or from the created variable, so the names of
the vertices of a token are the label of its place, and equivalent vertices have the same name. Conversely, a later
vertex that gets an old name is identified, through an output that contains it (every created vertex occurs in an
output), with the corresponding vertex of an old member of the transition, and two vertices with the same new name are
identified through the corresponding outputs of two equivalent events. This also holds if an old name has several
creating transitions, which happens when D merges tokens created by different rules or at different output positions. ∎

So the folded multihistory H / ≈ is Q_N together with new places and transitions, and:

- (S1) a new place has exactly one producing transition, which is new;
- (S2) a new transition only produces new places, and an old transition only consumes old places;
- (S3) the names of the vertices created by old transitions are old, and the names created by new transitions are new
  and determine the transition.

In these terms, D is valid if and only if no two different vertices with the same name co-exist.

## Where a Violation Can Be

**Lemma 2 (persistence).** Let E ⊆ C be configurations, and let u be a vertex that is initial or created by an event of
E. If u is present in the cut of C, it is present in the cut of E.

_Proof._ If no token of the cut of E contains u, no event after E can create a token that contains u, because the
vertices of outputs are vertices of inputs or new. ∎

**Lemma 3 (the old part runs first).** For a configuration C, let C_old be the set of its events with old images. Then
C_old is a configuration, all tokens of its cut are in old places, and its cut contains every token in an old place that
is consumed by an event of C outside C_old.

_Proof._ By (S2) the inputs of an event with an old image are in old places, and by (S1) and (S2) a token in an old
place is initial or created by an event with an old image. So C_old contains the creators of the inputs of its events. A
token in an old place that is consumed by a new event of C is created in C_old and is not consumed by another event of
C. ∎

**Lemma 4 (no causality inside a new class).** Two different events with the same new image are concurrent or in
conflict.

_Proof._ Suppose e < e′ and π(e) is new. On a causal chain from e to e′, the image of every event after e is a term that
has the image of the previous event of the chain as a proper subterm: it consumes a new place ⟨s, j⟩ created by that
event, so it is new by (S2) and contains s. The size of the terms strictly increases along the chain, so π(e′) ≠ π(e). ∎

**Theorem 1.** D is not valid in H if and only if

- (old) there is a configuration C of events with old images such that two different vertices with the same name are
  present in the cut of C, or
- (new) there is a new transition s whose rule creates a vertex, and two concurrent events e ≠ e′ with π(e) = π(e′) = s.

_Proof._ Both imply that D is not valid: in (new) the outputs of e and e′ that contain their j-th created vertices are
concurrent. Conversely, let u ≠ w have the same name and be present in the cut of a configuration C. If the name is old,
the creators of u and w have old images by (S3), so they are in C_old (or the vertices are initial), and by Lemma 2 both
vertices are present in the cut of C_old, which is (old). If the name is new, then by (S3) u and w are the j-th vertices
created by two different events e and e′ of C with the same new image. They are not in conflict, so by Lemma 4 they are
concurrent, which is (new). ∎

In the growth example, the violation is in the old part: the merged event creates a vertex with the old name 2 while
another vertex with this name is present. A violation in the new part is two events that are not in H_N yet, are merged,
and can both happen in one history. For example:

```wl
In[] := DeduplicateTokens[
          GenerateMultihistory[HypergraphSubstitutionSystem[{{1, 2}} -> {{1, 3}}], MaxGeneration -> 0] @
            {{1, 1}, {1, 1}},
          1, 2]
```

```text
DeduplicateTokens::notValidForAllGenerations: The deduplication in DeduplicateTokens[...] is valid up to generation 0,
  but not for all generations, because hyperedges {{1, 1}} can exist twice at the same time and match rule 1 both
  times, and the two events are merged although the vertices they create are different. "AllGenerations" -> False
  allows such deduplications.
```

## Reduction to Coverability

A Petri net has places and transitions. A _marking_ is a multiset of places. A transition t has multisets pre(t) and
post(t) of places that it consumes and produces. It can _fire_ at a marking M that contains pre(t), which gives the
marking M − pre(t) + post(t). A multiset of places is _coverable_ if some marking that can be reached from the initial
marking by firing transitions contains it. Coverability is decidable (Karp and Miller, 1969), in exponential space
(Rackoff, 1978).

### Violations in the Old Part

Read Q_N as a Petri net with the initial marking M_0, forgetting the order of inputs and outputs. The names _created_ by
a transition t are the names at the positions of the created variables of its rule in its outputs. A firing of t at a
marking M is a _collision_ if a name created by t occurs in the label of a place of M − pre(t). Multiplicities matter:
if t consumes two tokens of a place p, a collision with a token that is left in p needs three tokens there. A created
name can also occur in the label of a consumed input. Then the old vertex disappears and its name is reused, as in the
triangle example, and that is not a collision. Two different vertices with the same name among the outputs of t alone
cannot occur, because an old member of t would have them too, and D is valid up to generation N.

**Proposition 2.** (old) holds if and only if some firing sequence of Q_N contains a collision, that is, if and only if
pre(t) + p is coverable in Q_N for some transition t of T_N and some place p of P_N whose label contains a name created
by t.

_Proof._ A configuration of events with old images, in any order compatible with causality, is a firing sequence of Q_N,
and the first moment at which two different vertices with the same name are present is a collision. Conversely, take a
firing sequence with a collision, and consider its first collision. Up to there, by induction, every firing is the image
of an event of H: names are different for different vertices of the current cut, the tokens in pre(t) have the labels of
the inputs of a member of t, which match the rule, so the tokens themselves match the rule with the same equalities of
vertices, and the event of H on these tokens has the image t. The collision is then a violation in H. ∎

### Violations in the New Part

Let Lab be the finite set of hyperedges over V_N that have the lengths of the hyperedges on the right-hand sides of the
rules. Let C be the finite net with places P_N ⊎ Lab and the following transitions. For every rule r and every sequence
(x_1, ..., x_k) of places of C whose labels match L_r (a place of Lab is its own label), except for the sequences of old
places that are the inputs of a transition of T_N with rule r:

- if r creates no vertices, there is a transition that consumes x_1, ..., x_k and produces the places of Lab given by
  R_r;
- if r creates vertices, there is a _bad_ transition that consumes x_1, ..., x_k (its outputs do not matter).

The net C describes what the new part can do as long as it does not create vertices: its tokens only have old names, and
only their labels matter.

**Proposition 3.** Assume that (old) does not hold. Then (new) holds if and only if there are a multiset U of places of
P_N and a bad transition b such that 2U is coverable in Q_N, and pre(b) is coverable in C from the initial marking U
using transitions that are not bad.

_Proof._ (⇐) Since (old) does not hold, every firing sequence of Q_N is the image of a configuration of H in which
different vertices have different names (proof of Proposition 2). Take such a configuration with a cut that covers 2U,
and choose two disjoint sets of tokens for U. Run the firing sequence of C on both sets in lockstep. No vertices are
created, and two different vertices with the same old name cannot appear (that would be (old) by Theorem 1), so every
step is a pair of events of H. By induction, the corresponding tokens of the two copies have the same image under π,
because the events have the same rule and the same images of inputs. At the end, two disjoint sequences of tokens with
the same images match the rule of b. The two events on them are concurrent, they have the same image, and that image is
new by the definition of the transitions of C, which is (new).

(⇒) Among the new transitions that create vertices and have two concurrent members, take one, s, with the smallest term,
and let e ≠ e′ be two concurrent members. If x_i = ⟨s_i, j⟩ is a new input place of s, the creators of the i-th inputs
of e and e′ are different members of s_i (the inputs of concurrent events are different), and they are not in conflict,
hence concurrent by Lemma 4. Repeating this along any path into the term shows that every transition that is a proper
subterm of s has two concurrent members. So by the choice of s none of them creates vertices, and all the tokens
involved have old names.

Define firing counts on the subterm transitions of s from the root down: n(s) = 1; for a subterm place x the demand d(x)
is the sum of n(s″) times the multiplicity of x among the inputs of s″ over the subterm transitions s″ that consume x;
and n(s′) is the largest demand of an output place of s′. Let U be the sum of n(s″) times the old input places of s″
over all subterm transitions s″. Let K be the set of events that precede e or e′, together with e and e′, and let ψ(s″)
be the number of events of K with the image s″. Then ψ(s″) ≥ 2 n(s″): ψ(s) ≥ 2, and for a subterm place x = ⟨s′, j⟩ the
events of K consume at least 2 d(x) different tokens of the place x, each of which is the j-th output of a different
member of s′ in K. So the new events of K consume at least 2U tokens in old places, and by Lemma 3 all of these are in
the cut of K_old, which is a marking that can be reached in Q_N. Starting from U and firing the images in C of the
proper subterm transitions in the order of increasing term size, n(s″) times each, covers the inputs of the image of s,
which is a bad transition. ∎

The condition of Proposition 3 is one coverability question in a finite net W. Its places are P_N, a second copy of P_N,
and Lab. Its transitions are the transitions of Q_N on the first copy, for every old place p a _transfer_ transition
that consumes two tokens of p and produces one token on the copy of p, and the transitions of C on the second copy and
on Lab. The condition holds if and only if pre(b) is coverable in W for some bad transition b. (Transfers and
transitions of C never produce tokens of the first copy, so, as in Lemma 3, a firing sequence of W can be reordered into
a firing sequence of Q_N, then all transfers, then a firing sequence of C.)

**Theorem 2.** It is decidable whether a deduplication is valid for all generations: check that it is valid up to
generation N, and then answer the finitely many coverability questions of Propositions 2 and 3.

Three remarks:

- If no old place can ever hold two tokens, only U = 0 is possible in Proposition 3, and the deduplication is valid for
  all generations if and only if (old) does not hold. Whatever the unfolded part computes, it cannot make such a
  deduplication invalid.
- Hypergraph substitution systems are computationally universal, and Petri nets are not. This is not a contradiction: in
  a valid deduplication, the events of a new transition that creates vertices are pairwise in conflict, so a single
  history sees the new part as a tree. The parts of the new part that a single history can see twice cannot create
  vertices, so they live on the finitely many old names, and that is a Petri net.
- The proof only uses that the firings of the folded net lift to events of H up to the first collision. It does not use,
  and it is not true, that H is the unfolding of the folded multihistory as a Petri net. A transition that consumes two
  tokens of one place has two members on the same two tokens, one for each order of the inputs, where the Petri net
  unfolding has one event.

## Hardness

Petri net coverability reduces to deciding that a deduplication of generation 0 is not valid. Take a Petri net with an
initial marking m_0 and a target place, in which every transition consumes something. Use one vertex v, encode the place
number i as the hyperedge that repeats v i times, and every transition as a rule that creates no vertices (all its
hyperedges use the same variable). Add the _alarm_ rule that turns the hyperedge of the target place into a hyperedge of
an unused length on a created vertex. Take the initial state with every token of m_0 twice, and let D merge the initial
tokens with equal contents. Then Q_0 has no transitions, M_0 = 2 m_0, (old) is impossible, and by Proposition 3 the
deduplication is not valid if and only if the target is coverable from some U ≤ m_0, that is, from m_0.

It can also be seen directly. If the target is coverable, running the same firing sequence on both copies gives two
concurrent merged alarm events that create different vertices. If the target is only coverable from 2 m_0 with both
copies cooperating, alarm events exist, but no two of them are concurrent and merged. For example, for the net with the
transition 2p -> q, the target q and m_0 = p, the two alarm events are in conflict.

So coverability reduces to the complement of the problem of this note. Coverability is EXPSPACE-hard (Lipton, 1976), and
EXPSPACE is closed under complement, so deciding validity for all generations is EXPSPACE-hard. In the other direction,
coverability in Q_N and W can be decided in space exponential in the size of these nets, and for fixed rules their size
is polynomial in the size of H_N. We have not tried to determine the complexity more precisely.

## How Many Generations Are Needed

One could try to answer the question by generating more generations and checking the deduplication there. That works for
many deduplications, but there is no number of generations that is enough.

**No fixed number is enough.** Take two copies of a chain of k rules that create no vertices, followed by a rule that
creates one, and merge the two copies at the start. For k = 3:

```wl
In[] := chainSystem = HypergraphSubstitutionSystem[{
          {{1, 1}} -> {{1, 1, 1}}, {{1, 1, 1}} -> {{1, 1, 1, 1}}, {{1, 1, 1, 1}} -> {{1, 1, 1, 1, 1}},
          {{1, 1, 1, 1, 1}} -> {{2}}}];
        DeduplicateTokens[GenerateMultihistory[chainSystem, MaxGeneration -> 0] @ {{1, 1}, {1, 1}}, 1, 2]
```

```text
DeduplicateTokens::notValidForAllGenerations: The deduplication in DeduplicateTokens[...] is valid up to generation 0,
  but not for all generations, because hyperedges {{1, 1, 1, 1, 1}} can exist twice at the same time and match rule 4
  both times, and the two events are merged although the vertices they create are different. "AllGenerations" ->
  False allows such deduplications.
```

Nothing is wrong with this deduplication up to generation 3. With `"AllGenerations" -> False`, `DeduplicateTokens` makes
this merge in the multihistories of generations 0 to 3, and only fails at generation 4, where the hyperedges `{2}` and
`{3}` are created by two merged events. In general, the first violation is at generation k + 1.

**The delay can be much longer than the rules.** A binary counter with n bits can be made of n rules that create no
vertices (bit i is a self-loop of length 2 i + 2 if it is zero and 2 i + 3 if it is one). Two merged copies of the
counter with a rule that creates a vertex when the counter overflows give a deduplication of generation 0 whose first
violation is at generation 2^n. Lipton's construction gives Petri nets in which covering a place needs a number of
firings that is doubly exponential in the size of the net, and with it the first violation is doubly exponentially late.
(Add a control token that every transition and the alarm consume and return. A configuration of generation g of the
doubled system then has at most 2g events, and the count in the proof of Proposition 3 turns two concurrent merged alarm
events of generation g into a covering sequence of the original net with at most g firings.)

**A computable bound exists.** If a multiset is coverable in a net with d places and size n, it is coverable by a firing
sequence of length at most L = n^(2^(O(d log d))) (Rackoff, 1978; Rosier and Yen, 1986), improved to n^(2^(O(d))) by
Künnemann, Mazowiecki, Schütze, Sinclair-Banks and Węgrzycki (2023). A covering sequence of length l for Proposition 2
or 3 gives a violation among at most 2l + 2 events. So D is valid in H if and only if it is valid up to generation
max(N, 2L + 2), where L is the bound for the net W. This number of generations is far too large to generate. The
practical procedure is a coverability algorithm on Q_N and W.

**It happens in random rules.** The rule `{{3, 1}, {2, 3}} -> {{2, 3}, {3, 2}, {3, 4}}` came from a random search. Its
multihistory from `{{1, 1}, {1, 2}}` has 5 tokens at generation 1, and 17, 107, 1,691 and 90,611 tokens at generations 2
to 5. The deduplication `{{1, 3}, {2, 5}}` of its first generation is valid up to generation 4, and not valid at
generation 5: two merged events on four accumulated copies of `{1, 1}` create different vertices in a history of six
events. The check sees this in the 5 tokens of generation 1:

```wl
In[] := randomSystem = HypergraphSubstitutionSystem[{{3, 1}, {2, 3}} -> {{2, 3}, {3, 2}, {3, 4}}];
        random = GenerateMultihistory[randomSystem, MaxGeneration -> 1] @ {{1, 1}, {1, 2}};
        {MaximalTokenDeduplications[random, "AllGenerations" -> False], MaximalTokenDeduplications[random]}
Out[] = {{{{2, 5}, {1, 3, 4}}}, {{{1, 3, 4}}, {{2, 5}, {3, 4}}}}
```

Up to generation 1, all three tokens `{1, 1}` can be merged together with the two tokens `{1, 2}` and `{1, 3}`. For all
generations, one has to choose between merging all three tokens `{1, 1}` and merging `{1, 2}` with `{1, 3}` and only two
of the tokens `{1, 1}`.

Among the 24,619 deduplications of small systems that we compared with generated multihistories (see [Checks](#checks)),
5,823 are not valid for all generations. 5,697 of them are already not valid one or two generations later, 101 need up
to four more generations, and 25 only fail in multihistories with thousands to hundreds of thousands of tokens.

## Implementation

`DeduplicateTokens`, `TokenDeduplicationGraph` and `MaximalTokenDeduplications` have the option `"AllGenerations"`,
which is `True` by default. They first fold the multihistory and check that the deduplication is valid up to its
generation, and then run the check of Theorem 2 on the folded multihistory
(`Kernel/deduplicationAllGenerationsCheck.m`). The check is a _backward_ coverability search (Abdulla, Čerāns, Jonsson
and Tsay, 1996):

- The search starts from the multisets that have to be covered. A multiset m is replaced by (m − post(t))⁺ + pre(t) for
  every transition t that produces a place of m, where ⁺ removes negative counts. This is the smallest marking from
  which firing t covers m. The target is coverable if and only if the initial marking contains one of the multisets
  found.
- A multiset that contains one that was already found is skipped, which makes the search finite (Dickson's lemma).
  Multisets that cannot be covered are remembered between the searches of one check.
- Multisets with more tokens in a place than the place can ever hold are skipped. The upper bounds on the numbers of
  tokens come from iterating bound(p) = M_0(p) + Σ_t uses(t) post(t)(p), where uses(t) is the smallest ⌊bound(q) /
  pre(t)(q)⌋ over the places q that t consumes, starting from infinity.
- For Proposition 2, the targets are pre(t) + p for the transitions t and the places p whose labels contain a name
  created by t.
- For Proposition 3, the net C is built by saturation: starting from the copies of the old places that can hold two
  tokens, all matches of the rules that are not transitions of Q_N are enumerated, and the places of Lab that they
  produce are added, until nothing new appears. If no match that creates vertices is found, there is nothing to cover.
  Otherwise, the targets are the inputs of these matches in the net W.

A forward search, as in the Karp-Miller algorithm, also works, but it enumerates the reachable markings of Q_N, that is,
all states of all histories, and a multihistory with 50 tokens and few merges has very many of them. The backward search
only looks at what a violation needs. On the 24,619 deduplications of the [Checks](#checks) section it never needed more
than 204 multisets, and it takes 4 to 8 milliseconds for multihistories with 25 to 44 tokens. If more than 10,000
multisets are needed, the functions give up with a message (`notCheckedForAllGenerations`, `notCheckedDeduplication`).

Deduplications that are valid for all generations are closed under merging less: if a deduplication is valid, every
deduplication whose closure is contained in its closure is valid. `TokenDeduplicationGraph` uses this to check only the
deduplications that are not below one that is known to be valid, and `MaximalTokenDeduplications` searches for the
maximal ones without enumerating the rest.

As an example, the following rules replace an edge with a path of two hyperedges of one of two kinds and replace these
hyperedges with edges again. The multihistory has 25 tokens at generation 3, and 393 deduplications are valid up to that
generation. 8 of them are not valid for all generations:

```wl
In[] := alternativesSystem = HypergraphSubstitutionSystem[{
          {{1, 2}} -> {{1, 3, 3}, {3, 2, 2}}, {{1, 2}} -> {{1, 3, 3, 3}, {3, 2, 2, 2}},
          {{1, 2, 2}} -> {{1, 2}}, {{1, 2, 2, 2}} -> {{1, 2}}}];
        alternatives[generation_] := GenerateMultihistory[alternativesSystem, MaxGeneration -> generation] @ {{1, 2}};
        VertexCount /@ {
          TokenDeduplicationGraph[alternatives[3], "AllGenerations" -> False], TokenDeduplicationGraph[alternatives[3]]}
Out[] = {393, 385}
```

One more generation does not show that anything is wrong with these 8 deduplications, and two more generations show
exactly what the check finds from generation 3:

```wl
In[] := VertexCount[TokenDeduplicationGraph[alternatives[#], 3, "AllGenerations" -> False]] & /@ {4, 5}
Out[] = {393, 385}

In[] := Sort[VertexList[TokenDeduplicationGraph[alternatives[3]]]] ===
          Sort[VertexList[TokenDeduplicationGraph[alternatives[5], 3, "AllGenerations" -> False]]]
Out[] = True
```

The check has the following restrictions:

- The multihistory has to be complete up to its generation. Multihistories generated with `MaxEvents` or
  `MaxDestroyerEvents` are different objects, and the argument of this note does not cover them.
- `HypergraphSubstitutionSystem` only supports rules whose inputs are not empty and are connected. The proof does not
  need this.
- Merged hyperedges must have the same length.

## Checks

### A Second Reading

The definitions, the claim and the proofs were given to another model (GPT 6.2 Astra), which was asked to break them,
starting with its own attempt to reduce the halting problem to this problem.

- Its reduction (two concurrent copies of a machine with merged initial tokens, and a halting rule that creates a
  vertex) fails at the first synchronized extension of the tape: two merged concurrent events that allocate a cell
  already make the deduplication invalid, and a simulation that uses finitely many names is a Petri net. It found no
  reduction that works.
- It found one counterexample to the construction as it was first written: the merged hyperedges were not required to
  have the same length, and a place that contains `{v}` and `{v, v}` has no single label. The definitions above require
  equal lengths, as the implementation does.
- It judged Lemmas 1 to 4, Theorem 1, Propositions 2 and 3, the net W and the reduction of the [Hardness](#hardness)
  section to be correct, with additions that are now in the text: the part of Lemma 1 about vertices, the proof of Lemma
  4 by the size of terms, created names and multiplicities in Proposition 2, and the control token in the doubly
  exponential example.

This is a second opinion of a model, not a proof check.

### Comparison with Generated Multihistories

The definition is the ground truth: a deduplication of the tokens up to generation g of a multihistory is checked for
all generations, and its closure is then computed in the multihistory generated further. If the check says that it is
valid, it has to be valid there. If the check says that it is not, generating far enough has to show a violation.

This was done for three families of systems: 24 systems that are chosen by hand or have a single random rule, and two
sets of about 130 systems with two random rules, hyperedges of lengths 1 to 3, about half of the rules creating no
vertices, and initial states with repeated hyperedges. The deduplications are made among the tokens of the first 0 to 3
generations of multihistories with at most 59 tokens. `DeduplicateTokens` with its default options gave the following:

|                                                     | family 1 | family 2 | family 3 |
| --------------------------------------------------- | -------- | -------- | -------- |
| systems                                             | 24       | 133      | 129      |
| deduplications valid up to their generation         | 5,352    | 7,616    | 11,651   |
| valid for all generations                           | 4,477    | 5,758    | 8,561    |
| not valid, violation in the old part                | 723      | 1,150    | 2,485    |
| not valid, violation in the new part                | 152      | 708      | 605      |
| valid, but not valid one or two generations later   | 0        | 0        | 0        |
| not valid, confirmed one or two generations later   | 866      | 1,741    | 3,090    |
| not valid, confirmed by generating further          | 9        | 117      | 0        |
| not valid, but still valid when no matches are left | 0        | 0        | 0        |

So none of the 18,796 deduplications that `DeduplicateTokens` makes is refuted by generating further, and every one of
the 5,823 that it refuses to make is confirmed. The split between the two kinds of violations is from a separate
prototype of the same search, which agrees with `DeduplicateTokens` on every one of these deduplications.

The following hand-made examples were checked at generation 0 or 1 and compared with the multihistory generated further.
In all of them the two agree:

- Two merged copies of a chain of k rules that create no vertices, followed by a rule that creates one (k = 1, 2, 4, 8,
  16): not valid, and the first violation is at generation k + 1. Without the last rule (k = 8): valid, and no matches
  are left after generation 8.
- Two merged copies of a binary counter with n bits, and a rule that creates a vertex when it overflows (n = 1, 2, 3):
  not valid, and the first violation is at generations 2, 4 and 8. Without the last rule (n = 2): valid.
- A merged loop that emits a token every time, and a rule that needs two (three) of these tokens to create a vertex: not
  valid, and the first violation is at generation 5 (7).
- k merged copies of a token d, with the rules d -> a, b and a, b -> new vertex: not valid if and only if k ≥ 2.
- k merged copies of a token d, with the rules d -> a, b and a, a -> new vertex: not valid if and only if k ≥ 4.

The last two test the count in Proposition 3: two concurrent merged events need twice the tokens of one, and an event
that consumes two tokens a needs two events that create them.

Most of the examples of this note are also tests of the package (`Tests/HypergraphSubstitutionSystemFolding.wlt`,
`Tests/TokenDeduplicationGraph.wlt`). The scripts of the comparison are not in the repository yet.

## Future Research

- The proofs need a review by a human. A formalization would need occurrence nets, the closure and Petri net
  coverability first, and it would still not check the step that is the most likely to be wrong, which is whether these
  definitions are what the code computes. The comparison with generated multihistories tests that step.
- A deduplication that is valid for all generations does not have to describe all generations, as the binary tree shows.
  When does a multihistory have a _finite_ folding that describes all generations, like the triangle? `AllGenerationsQ`
  checks a given folded multihistory. We expect that the existence of one is undecidable, but we have no proof.
- Maximal deduplications are not unique: the random rule above has two, and the alternatives system has 17 at
  generation 3. Their number grows fast, because the choices made in different parts of a multihistory are multiplied:
  the 27 tokens of the second generation of the triangle example have more than 5,000 maximal deduplications that are
  valid up to that generation, which `MaximalTokenDeduplications` does not list within its limit. The ones that leave
  the fewest tokens are found without listing the others (`"FewestTokens" -> True`), and for the triangle it is only the
  folding into three tokens from the [examples](#examples). Is there a natural choice among maximal deduplications other
  than the fewest tokens, and can it be found without a search?
- What is the exact complexity of the problem, between EXPSPACE-hardness and the bounds that follow from coverability?
- Multihistories generated with `MaxEvents` or `MaxDestroyerEvents`, and merges of hyperedges of different lengths, are
  not covered.

## References

- P. A. Abdulla, K. Čerāns, B. Jonsson and Y.-K. Tsay, "General decidability theorems for infinite-state systems",
  Proceedings of the 11th Annual IEEE Symposium on Logic in Computer Science (1996).
- J. Engelfriet, "Branching processes of Petri nets", Acta Informatica 28 (1991).
- R. M. Karp and R. E. Miller, "[Parallel program schemata](<https://doi.org/10.1016/S0022-0000(69)80011-5>)", Journal
  of Computer and System Sciences 3 (1969).
- M. Künnemann, F. Mazowiecki, L. Schütze, H. Sinclair-Banks and K. Węgrzycki, "[Coverability in VASS revisited:
  improving Rackoff's bound to obtain conditional optimality](https://arxiv.org/abs/2305.01581)" (2023).
- R. J. Lipton, "The reachability problem requires exponential space", Research Report 62, Department of Computer
  Science, Yale University (1976).
- M. Nielsen, G. Plotkin and G. Winskel, "Petri nets, event structures and domains, part I", Theoretical Computer
  Science 13 (1981).
- C. Rackoff, "[The covering and boundedness problems for vector addition
  systems](<https://doi.org/10.1016/0304-3975(78)90036-1>)", Theoretical Computer Science 6 (1978).
- L. E. Rosier and H.-C. Yen, "[A multiparameter analysis of the boundedness problem for vector addition
  systems](<https://doi.org/10.1016/0022-0000(86)90006-1>)", Journal of Computer and System Sciences 32 (1986).
