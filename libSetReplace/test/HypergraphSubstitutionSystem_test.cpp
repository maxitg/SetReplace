#include "HypergraphSubstitutionSystem.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <atomic>
#include <functional>
#include <limits>
#include <optional>
#include <unordered_map>
#include <vector>

#include "AtomsIndex.hpp"
#include "HypergraphMatcher.hpp"
#include "Rule.hpp"

namespace SetReplace {
HypergraphSubstitutionSystem testSystem(const uint64_t maxDestroyerEvents,
                                        const EventSelectionFunction eventSelectionFunction) {
  // Negative atoms refer to patterns (useful for rules)
  std::vector<Rule> rules;
  auto aRule = Rule({{{-1}, {-1, -2}}, {{-2}}, eventSelectionFunction});
  rules.push_back(aRule);

  // make two "particles" {1} and {3} which will traverse the graph deleting edges in their path
  std::vector<AtomsVector> initialTokens = {{1}, {1, 2}, {3}, {3, 4}, {2, 5}, {4, 5}, {5, 6}};

  HypergraphMatcher::OrderingSpec orderingSpec = {
      {HypergraphMatcher::OrderingFunction::SortedInputTokenIndices, HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::InputTokenIndices, HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::RuleIndex, HypergraphMatcher::OrderingDirection::Normal}};
  HypergraphMatcher::EventDeduplication eventDeduplication = HypergraphMatcher::EventDeduplication::None;
  unsigned int randomSeed = 0;
  return HypergraphSubstitutionSystem(
      rules, initialTokens, maxDestroyerEvents, orderingSpec, eventDeduplication, randomSeed);
}

constexpr auto doNotAbort = []() { return false; };

constexpr int64_t max64int = std::numeric_limits<int64_t>::max();

TEST(HypergraphSubstitutionSystem, globalSpacelike) {
  // Singleway systems are always spacelike, so it's not necessary to specify a spacelike selection function
  HypergraphSubstitutionSystem aSystem = testSystem(1, EventSelectionFunction::All);
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxEvents = 2;
  EXPECT_EQ(aSystem.replace(stepSpec, doNotAbort), 2);
  EXPECT_EQ(aSystem.maxCompleteGeneration(doNotAbort), 1);
  EXPECT_EQ(aSystem.terminationReason(), HypergraphSubstitutionSystem::TerminationReason::MaxEvents);
  EXPECT_EQ(aSystem.tokens(), (std::vector<AtomsVector>{{1}, {1, 2}, {3}, {3, 4}, {2, 5}, {4, 5}, {5, 6}, {2}, {4}}));

  EXPECT_EQ(aSystem.events()[2].generation, 1);
  EXPECT_EQ(aSystem.events()[2].inputTokens, (std::vector<TokenID>{2, 3}));
  EXPECT_EQ(aSystem.events()[2].outputTokens, (std::vector<TokenID>{8}));
  EXPECT_EQ(aSystem.events()[2].rule, 0);

  EXPECT_EQ(aSystem.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 3);
  // in the global spacelike case, only one of the {5}'s can make it to {6} because there is only one {5, 6} to use.
  EXPECT_EQ(aSystem.tokens(),
            (std::vector<AtomsVector>{{1}, {1, 2}, {3}, {3, 4}, {2, 5}, {4, 5}, {5, 6}, {2}, {4}, {5}, {5}, {6}}));
}

TEST(HypergraphSubstitutionSystem, matchAllMultiway) {
  HypergraphSubstitutionSystem aSystem = testSystem(max64int, EventSelectionFunction::All);
  // Unlike the global spacelike case, the token {5, 6} can now be used twice, so there is an extra event
  EXPECT_EQ(aSystem.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 6);
  // and two {6}'s in the list of tokens
  EXPECT_EQ(aSystem.tokens(),
            (std::vector<AtomsVector>{{1}, {1, 2}, {3}, {3, 4}, {2, 5}, {4, 5}, {5, 6}, {2}, {4}, {5}, {5}, {6}, {6}}));
}

HypergraphSubstitutionSystem testSystemMaxDestroyerEvents(const uint64_t maxDestroyerEvents,
                                                          const EventSelectionFunction eventSelectionFunction) {
  std::vector<Rule> rules;
  // {{1, 2}, {2, 3}} -> {{2, 3}, {2, 4}, {3, 4}, {2, 1}}
  auto aRule = Rule({{{-1, -2}, {-2, -3}}, {{-2, -3}, {-2, -4}, {-3, -4}, {-2, -1}}, eventSelectionFunction});
  rules.push_back(aRule);

  std::vector<AtomsVector> initialTokens = {{1, 1}, {1, 1}};

  HypergraphMatcher::OrderingSpec orderingSpec = {
      {HypergraphMatcher::OrderingFunction::SortedInputTokenIndices, HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::InputTokenIndices, HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::RuleIndex, HypergraphMatcher::OrderingDirection::Normal}};
  HypergraphMatcher::EventDeduplication eventDeduplication = HypergraphMatcher::EventDeduplication::None;
  unsigned int randomSeed = 0;
  return HypergraphSubstitutionSystem(
      rules, initialTokens, maxDestroyerEvents, orderingSpec, eventDeduplication, randomSeed);
}

TEST(HypergraphSubstitutionSystem, maxDestroyerEvents1) {
  HypergraphSubstitutionSystem aSpacelikeSystem = testSystemMaxDestroyerEvents(1, EventSelectionFunction::Spacelike);
  HypergraphSubstitutionSystem anAllSystem = testSystemMaxDestroyerEvents(1, EventSelectionFunction::All);
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxEvents = 5;

  EXPECT_EQ(aSpacelikeSystem.replace(stepSpec, doNotAbort), anAllSystem.replace(stepSpec, doNotAbort));

  EXPECT_EQ(aSpacelikeSystem.tokens(), anAllSystem.tokens());
  for (int i = 0; i <= stepSpec.maxEvents; ++i) {
    EXPECT_EQ(aSpacelikeSystem.events()[i].inputTokens, anAllSystem.events()[i].inputTokens);
    EXPECT_EQ(aSpacelikeSystem.events()[i].outputTokens, anAllSystem.events()[i].outputTokens);
  }
}

std::unordered_map<TokenID, uint64_t> getDestroyerEventsCountMap(const std::vector<Event>& events) {
  std::unordered_map<TokenID, uint64_t> destroyerEventsCountMap;
  for (const auto& event : events) {
    for (const auto& id : event.inputTokens) {
      destroyerEventsCountMap[id] += 1;
    }
  }
  return destroyerEventsCountMap;
}

TEST(HypergraphSubstitutionSystem, maxDestroyerEventsN) {
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxEvents = 50;

  for (int n = 0; n <= 20; ++n) {
    HypergraphSubstitutionSystem aSpacelikeSystem = testSystemMaxDestroyerEvents(n, EventSelectionFunction::Spacelike);
    aSpacelikeSystem.replace(stepSpec, doNotAbort);

    const auto& destroyerEventsCountMap = getDestroyerEventsCountMap(aSpacelikeSystem.events());
    for (auto& iterator : destroyerEventsCountMap) {
      EXPECT_LE(iterator.second, n);
    }
  }
}

TEST(HypergraphSubstitutionSystem, maxDestroyerEventsMultiwaySpacelike) {
  HypergraphSubstitutionSystem aSystem2 = testSystemMaxDestroyerEvents(2, EventSelectionFunction::Spacelike);
  HypergraphSubstitutionSystem aSystem3 = testSystemMaxDestroyerEvents(3, EventSelectionFunction::Spacelike);
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxEvents = 5;

  EXPECT_EQ(aSystem2.replace(stepSpec, doNotAbort), aSystem3.replace(stepSpec, doNotAbort));

  EXPECT_EQ(aSystem2.events()[5].inputTokens, (std::vector<TokenID>{5, 3}));
  EXPECT_EQ(aSystem2.events()[5].outputTokens, (std::vector<TokenID>{18, 19, 20, 21}));

  EXPECT_EQ(aSystem3.events()[5].inputTokens, (std::vector<TokenID>{2, 5}));
  EXPECT_EQ(aSystem3.events()[5].outputTokens, (std::vector<TokenID>{18, 19, 20, 21}));
}

TEST(HypergraphSubstitutionSystem, replaceOnce) {
  HypergraphMatcher::OrderingSpec orderingSpec = {
      {HypergraphMatcher::OrderingFunction::SortedInputTokenIndices, HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::ReverseSortedInputTokenIndices,
       HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::InputTokenIndices, HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::RuleIndex, HypergraphMatcher::OrderingDirection::Normal}};

  HypergraphSubstitutionSystem system(
      {{{{-1}}, {{-1, -1}}}}, {{1}}, 1, orderingSpec, HypergraphMatcher::EventDeduplication::None, 0);
  EXPECT_EQ(system.replaceOnce(doNotAbort), 1);
}

TEST(HypergraphSubstitutionSystem, multiruleSeeding) {
  std::array<int, 2> replacedTokenCounts = {0, 0};
  constexpr int trialCount = 100;
  for (int i = 0; i < trialCount; ++i) {
    HypergraphSubstitutionSystem system(
        {{{{1, 2}}, {}}, {{{2, 3}}, {}}}, {{1, 2}, {2, 3}}, 1, {}, HypergraphMatcher::EventDeduplication::None, 123);
    system.replaceOnce(doNotAbort);
    ++replacedTokenCounts[system.events()[1].inputTokens[0]];
  }
  EXPECT_EQ(std::max(replacedTokenCounts[0], replacedTokenCounts[1]), trialCount);
}

// Tries to apply one event of the rules to {{1}} with deduplication, and requests an abort once the matching and the
// given number of comparisons of outputs are done. Deduplication polls for aborts before each comparison and after the
// last one, so it must see the abort before the event is applied.
void expectDeduplicationAbort(const std::vector<Rule>& rules, const int comparisonCount) {
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxEvents = 1;

  // Count the polls of the matching itself, which deduplication does not change
  std::atomic<int> matchingPollCount{0};
  HypergraphSubstitutionSystem systemWithoutDeduplication(
      rules, {{1}}, 1, {}, HypergraphMatcher::EventDeduplication::None, 0);
  systemWithoutDeduplication.replace(stepSpec, [&matchingPollCount]() {
    ++matchingPollCount;
    return false;
  });

  const int lastPollWithoutAbort = matchingPollCount + comparisonCount;
  std::atomic<int> pollCount{0};
  HypergraphSubstitutionSystem system(
      rules, {{1}}, 1, {}, HypergraphMatcher::EventDeduplication::SameInputSetIsomorphicOutputs, 0);
  EXPECT_THROW(
      system.replace(stepSpec, [&pollCount, lastPollWithoutAbort]() { return ++pollCount > lastPollWithoutAbort; }),
      HypergraphMatcher::Error);
  EXPECT_EQ(system.terminationReason(), HypergraphSubstitutionSystem::TerminationReason::Aborted);
  EXPECT_EQ(system.events().size(), 1u);  // only the initial event
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationAbort) {
  // Outputs {{-2}}, {{-2}, {-2}}, ... have different numbers of tokens, so deduplication compares them without running
  // the nested matcher, which polls for aborts on its own.
  std::vector<Rule> rules;
  for (int i = 1; i <= 10; ++i) {
    rules.push_back({{{-1}}, std::vector<AtomsVector>(i, {-2}), EventSelectionFunction::All});
  }
  // Request an abort once the matching and the first of the 45 comparisons are done, so that deduplication must see it
  // between comparisons, not only after the last one
  expectDeduplicationAbort(rules, 1);
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationAbortAfterLastComparison) {
  // The outputs {{-2}} and {{-2}, {-2}} have different numbers of tokens, so their only comparison does not run the
  // nested matcher.
  const std::vector<Rule> rules = {{{{-1}}, {{-2}}, EventSelectionFunction::All},
                                   {{{-1}}, {{-2}, {-2}}, EventSelectionFunction::All}};
  // Request an abort once the comparison is done, as if the time constraint ran out during it, so that only a poll
  // after the last comparison can see it
  expectDeduplicationAbort(rules, 1);
}

// Counts the events of one multiway generation with deduplication, for both orders of the rules, because the
// isomorphism check treats its two outputs differently
std::vector<int64_t> deduplicatedEventCounts(const Rule& firstRule,
                                             const Rule& secondRule,
                                             const std::vector<AtomsVector>& initialTokens) {
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxGenerationsLocal = 1;
  std::vector<int64_t> eventCounts;
  for (const auto& rules : {std::vector<Rule>{firstRule, secondRule}, std::vector<Rule>{secondRule, firstRule}}) {
    HypergraphSubstitutionSystem system(
        rules, initialTokens, max64int, {}, HypergraphMatcher::EventDeduplication::SameInputSetIsomorphicOutputs, 0);
    eventCounts.push_back(system.replace(stepSpec, doNotAbort));
  }
  return eventCounts;
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationNewAtomVsInputAtom) {
  // The output {{1, 1}} is an instance of {{1, -2}}, but they are not isomorphic, so both events must stay
  const Rule firstRule = {{{-1}}, {{-1, -1}}, EventSelectionFunction::All};
  const Rule secondRule = {{{-1}}, {{-1, -2}}, EventSelectionFunction::All};
  EXPECT_EQ(deduplicatedEventCounts(firstRule, secondRule, {{1}}), (std::vector<int64_t>{2, 2}));
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationTwoNewAtomsVsOne) {
  // The output {{-2}, {-2}} is an instance of {{-2}, {-3}}, but they are not isomorphic, so both events must stay
  const Rule firstRule = {{{-1}}, {{-2}, {-2}}, EventSelectionFunction::All};
  const Rule secondRule = {{{-1}}, {{-2}, {-3}}, EventSelectionFunction::All};
  EXPECT_EQ(deduplicatedEventCounts(firstRule, secondRule, {{1}}), (std::vector<int64_t>{2, 2}));
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationIsomorphicOutputs) {
  // The outputs {{1, -2}, {-2, -3}} and {{-3, -2}, {1, -3}} of different rules are the same up to renaming of new
  // atoms and the token order, so only one event must stay
  const Rule firstRule = {{{-1}}, {{-1, -2}, {-2, -3}}, EventSelectionFunction::All};
  const Rule secondRule = {{{-1}}, {{-3, -2}, {-1, -3}}, EventSelectionFunction::All};
  EXPECT_EQ(deduplicatedEventCounts(firstRule, secondRule, {{1}}), (std::vector<int64_t>{1, 1}));
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationSmallAtoms) {
  // The outputs {{-3, 1}} and {{2, -3}} are not isomorphic, so both events must stay. 1, which only the first output
  // has, is the smallest positive atom that the second output lacks.
  const Rule firstRule = {{{-1, -2}}, {{-3, -1}}, EventSelectionFunction::All};
  const Rule secondRule = {{{-1, -2}}, {{-2, -3}}, EventSelectionFunction::All};
  EXPECT_EQ(deduplicatedEventCounts(firstRule, secondRule, {{1, 2}}), (std::vector<int64_t>{2, 2}));
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationLargeAtoms) {
  // Above the atom that isomorphic() appends to every token
  constexpr Atom m = 1'000'000'000'000'000'000;
  // The outputs {{-3, m}} and {{m + 1, -3}} are not isomorphic, so both events must stay. m + 1, which only the second
  // output has, is the smallest atom above the first output.
  const Rule firstRule = {{{-1, -2}}, {{-3, -1}}, EventSelectionFunction::All};
  const Rule secondRule = {{{-1, -2}}, {{-2, -3}}, EventSelectionFunction::All};
  EXPECT_EQ(deduplicatedEventCounts(firstRule, secondRule, {{m, m + 1}}), (std::vector<int64_t>{2, 2}));
}

// Counts the matches of the rules to the initial tokens that deduplication keeps, for both orders of the rules, like
// deduplicatedEventCounts. Unlike it, this applies no events, so it creates no atoms, which lets rule outputs have
// atoms up to max64int even if new atoms are numbered above the explicit atoms of the rules.
std::vector<size_t> deduplicatedMatchCounts(const Rule& firstRule,
                                            const Rule& secondRule,
                                            const std::vector<AtomsVector>& initialTokens) {
  const GetAtomsVectorFunc getAtomsVector = [&initialTokens](const TokenID& tokenID) -> const AtomsVector& {
    return initialTokens.at(tokenID);
  };
  // Token separations only matter for spacelike rules
  const GetTokenSeparationFunc getTokenSeparation = [](const TokenID&, const TokenID&) -> SeparationType {
    return SeparationType::Unknown;
  };
  std::vector<TokenID> tokenIDs;
  for (TokenID i = 0; i < static_cast<TokenID>(initialTokens.size()); ++i) tokenIDs.push_back(i);

  std::vector<size_t> matchCounts;
  for (const auto& rules : {std::vector<Rule>{firstRule, secondRule}, std::vector<Rule>{secondRule, firstRule}}) {
    AtomsIndex atomsIndex(getAtomsVector);
    atomsIndex.addTokens(tokenIDs);
    HypergraphMatcher matcher(rules,
                              &atomsIndex,
                              getAtomsVector,
                              getTokenSeparation,
                              {},
                              HypergraphMatcher::EventDeduplication::SameInputSetIsomorphicOutputs);
    matcher.addMatchesInvolvingTokens(tokenIDs, doNotAbort);
    matchCounts.push_back(matcher.allMatches().size());
  }
  return matchCounts;
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationAtomsNearMaximum) {
  // The outputs {{-2, -3, -3, -4, max64int - 1}} and {{-2, -3, -4, -4, max64int - 1}} are not isomorphic, so both
  // matches must stay. Temporary atoms above max64int - 1 would overflow to negative atoms, which the matcher treats as
  // patterns that match any atom.
  const Rule firstRule = {{{-1}}, {{-2, -3, -3, -4, max64int - 1}}, EventSelectionFunction::All};
  const Rule secondRule = {{{-1}}, {{-2, -3, -4, -4, max64int - 1}}, EventSelectionFunction::All};
  EXPECT_EQ(deduplicatedMatchCounts(firstRule, secondRule, {{1}}), (std::vector<size_t>{2, 2}));

  // The outputs {{-2, 1}} and {{-2, max64int}} are not isomorphic either. Only one of them has max64int, and the
  // temporary atoms of the other one must not overflow because of it. With overflowing temporary atoms, both matches
  // still stay here, because 1 never matches max64int, so this case fails only under UBSan, which CI does not run. It
  // documents the case, and the first pair catches the overflow.
  const Rule thirdRule = {{{-1}}, {{-2, 1}}, EventSelectionFunction::All};
  const Rule fourthRule = {{{-1}}, {{-2, max64int}}, EventSelectionFunction::All};
  EXPECT_EQ(deduplicatedMatchCounts(thirdRule, fourthRule, {{1}}), (std::vector<size_t>{2, 2}));
}

TEST(HypergraphSubstitutionSystem, abortKeepsNoMatchesOfRemovedTokens) {
  // A caller can remove the tokens of an aborted call before the next call, so that call must not insert the matches
  // that the aborted one found
  const std::vector<Rule> rules = {{{{-1}}, {}, EventSelectionFunction::All}};
  const std::vector<AtomsVector> tokens = {{1}, {2}};
  const GetAtomsVectorFunc getAtomsVector = [&tokens](const TokenID& tokenID) -> const AtomsVector& {
    return tokens.at(tokenID);
  };
  const GetTokenSeparationFunc getTokenSeparation = [](const TokenID&, const TokenID&) -> SeparationType {
    return SeparationType::Unknown;
  };

  // Abort at each poll in turn, in the matching and in deduplication, until a call finishes without an abort
  for (int abortPoll = 1;; ++abortPoll) {
    AtomsIndex atomsIndex(getAtomsVector);
    atomsIndex.addTokens({0, 1});
    HypergraphMatcher matcher(rules,
                              &atomsIndex,
                              getAtomsVector,
                              getTokenSeparation,
                              {},
                              HypergraphMatcher::EventDeduplication::SameInputSetIsomorphicOutputs);
    int pollCount = 0;
    try {
      matcher.addMatchesInvolvingTokens({0, 1}, [&pollCount, abortPoll]() { return ++pollCount >= abortPoll; });
      break;
    } catch (const HypergraphMatcher::Error&) {
    }
    matcher.removeMatchesInvolvingTokens({0, 1});
    atomsIndex.removeTokens({0, 1});
    matcher.addMatchesInvolvingTokens({}, doNotAbort);
    EXPECT_TRUE(matcher.allMatches().empty()) << "abort at poll " << abortPoll;
  }
}

TEST(HypergraphSubstitutionSystem, newAtomsDoNotReuseExplicitRuleAtoms) {
  // Explicit atoms 2 (input of the second rule) and 3 (its output) are not in the initial state. The atom created by
  // the first rule must differ from both: as 2, it would make the second rule match the new token, and as 3, it would
  // be the same vertex as the output literal.
  HypergraphSubstitutionSystem system(
      {{{{-1}}, {{-2, -2}}}, {{{2, 2}}, {{3}}}}, {{1}}, 1, {}, HypergraphMatcher::EventDeduplication::None, 0);
  EXPECT_EQ(system.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 1);
  const auto tokens = system.tokens();
  ASSERT_EQ(tokens.size(), 2);
  EXPECT_EQ(tokens[1][0], tokens[1][1]);
  EXPECT_GT(tokens[1][0], 3);
}

TEST(HypergraphSubstitutionSystem, newAtomsDoNotReuseExplicitRuleInputAtoms) {
  // Explicit atom 2 only in a rule input. As 2, the new atom would make the second rule fire.
  HypergraphSubstitutionSystem system(
      {{{{-1}}, {{-2, -2}}}, {{{2, 2}}, {}}}, {{1}}, 1, {}, HypergraphMatcher::EventDeduplication::None, 0);
  EXPECT_EQ(system.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 1);
  const auto tokens = system.tokens();
  ASSERT_EQ(tokens.size(), 2);
  EXPECT_NE(tokens[1][0], 2);
}

TEST(HypergraphSubstitutionSystem, newAtomsDoNotReuseExplicitRuleOutputAtoms) {
  // Explicit atom 2 only in a rule output. As 2, the new atom would be the same vertex as that literal.
  HypergraphSubstitutionSystem system(
      {{{{-1}}, {{-2, 2}}}}, {{1}}, 1, {}, HypergraphMatcher::EventDeduplication::None, 0);
  EXPECT_EQ(system.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 1);
  const auto tokens = system.tokens();
  ASSERT_EQ(tokens.size(), 2);
  EXPECT_NE(tokens[1][0], 2);
}

// The error that a function throws, or nothing if it does not throw one.
std::optional<HypergraphSubstitutionSystem::Error> thrownError(const std::function<void()>& function) {
  try {
    function();
  } catch (const HypergraphSubstitutionSystem::Error& error) {
    return error;
  }
  return std::nullopt;
}

TEST(HypergraphSubstitutionSystem, newAtomsStartAfterLargestAtom) {
  HypergraphSubstitutionSystem system({{{{-1}}, {{-2}}}}, {{1}}, 1, {}, HypergraphMatcher::EventDeduplication::None, 0);
  EXPECT_EQ(system.replaceOnce(doNotAbort), 1);
  EXPECT_EQ(system.tokens(), (std::vector<AtomsVector>{{1}, {2}}));
}

TEST(HypergraphSubstitutionSystem, newAtomsUpToLargestAtomValue) {
  HypergraphSubstitutionSystem system(
      {{{{-1}}, {{-2}}}}, {{max64int - 1}}, 1, {}, HypergraphMatcher::EventDeduplication::None, 0);
  EXPECT_EQ(system.replaceOnce(doNotAbort), 1);
  EXPECT_EQ(system.tokens(), (std::vector<AtomsVector>{{max64int - 1}, {max64int}}));
  // No atom is left for the second event, which is not added.
  EXPECT_EQ(thrownError([&system]() { system.replaceOnce(doNotAbort); }),
            HypergraphSubstitutionSystem::Error::AtomCountOverflow);
  EXPECT_EQ(system.events().size(), 2);
  EXPECT_EQ(system.tokens().size(), 2);
}

TEST(HypergraphSubstitutionSystem, eventDeduplicationNewAtomsAfterExplicitRuleAtoms) {
  // The first rule creates {m, m + 1}, where the new atom m + 1 comes right after the explicit atom m. The other two
  // rules turn it into {{-3, m, 1}} and {{m + 1, -3, 1}}, which are not isomorphic, so both events must stay. Both
  // orders of these rules, because the isomorphism check treats its two outputs differently. m is above the atom that
  // isomorphic() appends to every token.
  constexpr Atom m = 1'000'000'000'000'000'000;
  const Rule newAtomRule = {{{-1}}, {{m, -2}}, EventSelectionFunction::All};
  const Rule secondRule = {{{-1, -2}}, {{-3, -1, 1}}, EventSelectionFunction::All};
  const Rule thirdRule = {{{-1, -2}}, {{-2, -3, 1}}, EventSelectionFunction::All};
  for (const auto& rules :
       {std::vector<Rule>{newAtomRule, secondRule, thirdRule}, std::vector<Rule>{newAtomRule, thirdRule, secondRule}}) {
    HypergraphSubstitutionSystem system(
        rules, {{1}}, max64int, {}, HypergraphMatcher::EventDeduplication::SameInputSetIsomorphicOutputs, 0);
    EXPECT_EQ(system.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 3);
    EXPECT_EQ(system.tokens()[1], (AtomsVector{m, m + 1}));
  }

  // With the explicit atom max64int - 1, the new atom is max64int, and the other two rules have no atom left. Their
  // outputs must still be compared without an overflow, which only UBSan detects here, because the evolution throws
  // AtomCountOverflow either way.
  const Rule nearMaximumRule = {{{-1}}, {{max64int - 1, -2}}, EventSelectionFunction::All};
  for (const auto& rules : {std::vector<Rule>{nearMaximumRule, secondRule, thirdRule},
                            std::vector<Rule>{nearMaximumRule, thirdRule, secondRule}}) {
    HypergraphSubstitutionSystem system(
        rules, {{1}}, max64int, {}, HypergraphMatcher::EventDeduplication::SameInputSetIsomorphicOutputs, 0);
    EXPECT_EQ(
        thrownError([&system]() { system.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort); }),
        HypergraphSubstitutionSystem::Error::AtomCountOverflow);
    EXPECT_EQ(system.tokens(), (std::vector<AtomsVector>{{1}, {max64int - 1, max64int}}));
  }
}
}  // namespace SetReplace
