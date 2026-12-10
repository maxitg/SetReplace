#include "HypergraphSubstitutionSystem.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <limits>
#include <unordered_map>
#include <vector>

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

// Events are made generation by generation, as GenerateMultihistory does it with token deduplication.
HypergraphSubstitutionSystem tokenDeduplicationSystem(
    const std::vector<Rule>& rules,
    const std::vector<AtomsVector>& initialTokens,
    const HypergraphSubstitutionSystem::TokenDeduplication tokenDeduplication,
    const uint64_t maxDestroyerEvents = max64int) {
  const HypergraphMatcher::OrderingSpec orderingSpec = {
      {HypergraphMatcher::OrderingFunction::ReverseSortedInputTokenIndices,
       HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::InputTokenIndices, HypergraphMatcher::OrderingDirection::Normal},
      {HypergraphMatcher::OrderingFunction::RuleIndex, HypergraphMatcher::OrderingDirection::Normal}};
  return HypergraphSubstitutionSystem(rules,
                                      initialTokens,
                                      maxDestroyerEvents,
                                      orderingSpec,
                                      HypergraphMatcher::EventDeduplication::None,
                                      0,
                                      tokenDeduplication);
}

TEST(HypergraphSubstitutionSystem, tokenDeduplicationLoop) {
  // The outputs are the inputs with the middle vertex replaced with a new one.
  const std::vector<Rule> rules = {{{{-1, -2}, {-2, -3}}, {{-1, -4}, {-4, -3}}, EventSelectionFunction::Spacelike}};
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxGenerationsLocal = 2;

  auto unfoldedSystem =
      tokenDeduplicationSystem(rules, {{1, 2}, {2, 3}, {3, 1}}, HypergraphSubstitutionSystem::TokenDeduplication::None);
  EXPECT_EQ(unfoldedSystem.replace(stepSpec, doNotAbort), 12);
  EXPECT_EQ(unfoldedSystem.tokens().size(), 27);

  auto system = tokenDeduplicationSystem(
      rules, {{1, 2}, {2, 3}, {3, 1}}, HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(system.replace(stepSpec, doNotAbort), 3);
  EXPECT_EQ(system.terminationReason(), HypergraphSubstitutionSystem::TerminationReason::Complete);
  EXPECT_EQ(system.tokens(), (std::vector<AtomsVector>{{1, 2}, {2, 3}, {3, 1}}));
  for (EventID event = 1; event <= 3; ++event) {
    EXPECT_EQ(system.events()[event].outputTokens, system.events()[event].inputTokens);
    EXPECT_EQ(system.events()[event].generation, 1);
  }

  // Vertex 2 is still in {2, 5} after {1, 2} and {2, 3} are replaced, so the new vertex is a different one.
  auto otherSystem = tokenDeduplicationSystem(
      rules, {{1, 2}, {2, 3}, {2, 5}}, HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  stepSpec.maxGenerationsLocal = 1;
  EXPECT_EQ(otherSystem.replace(stepSpec, doNotAbort), 2);
  EXPECT_EQ(otherSystem.tokens(), (std::vector<AtomsVector>{{1, 2}, {2, 3}, {2, 5}, {1, 7}, {7, 3}, {1, 8}, {8, 5}}));
  EXPECT_EQ(otherSystem.events()[1].outputTokens, (std::vector<TokenID>{3, 4}));
  EXPECT_EQ(otherSystem.events()[2].outputTokens, (std::vector<TokenID>{5, 6}));
}

TEST(HypergraphSubstitutionSystem, tokenDeduplicationSameInputs) {
  // Both matches to {1, 2} and {1, 3} make an edge from 1 to a new vertex.
  const std::vector<Rule> rules = {{{{-1, -2}, {-1, -3}}, {{-1, -4}}, EventSelectionFunction::Spacelike}};
  auto system =
      tokenDeduplicationSystem(rules, {{1, 2}, {1, 3}}, HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(system.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 2);
  EXPECT_EQ(system.tokens(), (std::vector<AtomsVector>{{1, 2}, {1, 3}, {1, 5}}));
  EXPECT_EQ(system.events()[1].inputTokens, (std::vector<TokenID>{0, 1}));
  EXPECT_EQ(system.events()[2].inputTokens, (std::vector<TokenID>{1, 0}));
  EXPECT_EQ(system.events()[1].outputTokens, (std::vector<TokenID>{2}));
  EXPECT_EQ(system.events()[2].outputTokens, (std::vector<TokenID>{2}));

  // Two new vertices are not one new vertex twice, in either order of the events. {1} and {2} keep the vertices of
  // {1, 2}, so that the new vertices cannot be named as them.
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxGenerationsLocal = 1;
  const Rule twoVerticesRule = {{{-1, -2}}, {{-3, -4}}, EventSelectionFunction::Spacelike};
  const Rule oneVertexRule = {{{-1, -2}}, {{-3, -3}}, EventSelectionFunction::Spacelike};
  auto differentOutputSystem = tokenDeduplicationSystem({twoVerticesRule, oneVertexRule},
                                                        {{1, 2}, {1}, {2}},
                                                        HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(differentOutputSystem.replace(stepSpec, doNotAbort), 2);
  EXPECT_EQ(differentOutputSystem.tokens(), (std::vector<AtomsVector>{{1, 2}, {1}, {2}, {4, 5}, {6, 6}}));
  auto reverseDifferentOutputSystem =
      tokenDeduplicationSystem({oneVertexRule, twoVerticesRule},
                               {{1, 2}, {1}, {2}},
                               HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(reverseDifferentOutputSystem.replace(stepSpec, doNotAbort), 2);
  EXPECT_EQ(reverseDifferentOutputSystem.tokens(), (std::vector<AtomsVector>{{1, 2}, {1}, {2}, {4, 4}, {5, 6}}));

  // Without {1} and {2}, the outputs of the first rule are its input with both vertices replaced.
  auto loopSystem = tokenDeduplicationSystem(
      {twoVerticesRule}, {{1, 2}}, HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(loopSystem.replace(stepSpec, doNotAbort), 1);
  EXPECT_EQ(loopSystem.tokens(), (std::vector<AtomsVector>{{1, 2}}));
}

TEST(HypergraphSubstitutionSystem, tokenDeduplicationSeveralEvents) {
  // {1, 4} is made from {1, 3} and {3, 4}, and from {1, 2} and {2, 4}, and no other tokens are left in both cases.
  const std::vector<Rule> rules = {{{{-1, -2}, {-2, -3}}, {{-1, -3}}, EventSelectionFunction::Spacelike}};
  const std::vector<AtomsVector> initialTokens = {{1, 2}, {2, 3}, {3, 4}};

  auto unfoldedSystem =
      tokenDeduplicationSystem(rules, initialTokens, HypergraphSubstitutionSystem::TokenDeduplication::None);
  EXPECT_EQ(unfoldedSystem.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 4);
  EXPECT_EQ(unfoldedSystem.tokens(),
            (std::vector<AtomsVector>{{1, 2}, {2, 3}, {3, 4}, {1, 3}, {2, 4}, {1, 4}, {1, 4}}));

  auto system =
      tokenDeduplicationSystem(rules, initialTokens, HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(system.replace(HypergraphSubstitutionSystem::StepSpecification(), doNotAbort), 4);
  EXPECT_EQ(system.tokens(), (std::vector<AtomsVector>{{1, 2}, {2, 3}, {3, 4}, {1, 3}, {2, 4}, {1, 4}}));
  EXPECT_EQ(system.events()[3].outputTokens, (std::vector<TokenID>{5}));
  EXPECT_EQ(system.events()[4].outputTokens, (std::vector<TokenID>{5}));
}

TEST(HypergraphSubstitutionSystem, tokenDeduplicationAlternatives) {
  // Two branches make {1, 4} and {4, 2} from {1, 2}, each with three events, the last two of which do not depend on
  // each other. The new atoms of the two branches get the same name.
  std::vector<Rule> rules = {{{{-1, -2}}, {{-1, -3, -3}, {-3, -2, -2}}, EventSelectionFunction::Spacelike},
                             {{{-1, -2}}, {{-1, -3, -3, -3}, {-3, -2, -2, -2}}, EventSelectionFunction::Spacelike},
                             {{{-1, -2, -2}}, {{-1, -2}}, EventSelectionFunction::Spacelike},
                             {{{-1, -2, -2, -2}}, {{-1, -2}}, EventSelectionFunction::Spacelike}};
  auto stepSpec = HypergraphSubstitutionSystem::StepSpecification();
  stepSpec.maxGenerationsLocal = 2;

  for (const auto tokenDeduplication : {HypergraphSubstitutionSystem::TokenDeduplication::None,
                                        HypergraphSubstitutionSystem::TokenDeduplication::SameContext}) {
    auto otherSystem = tokenDeduplicationSystem(rules, {{1, 2}}, tokenDeduplication);
    EXPECT_EQ(otherSystem.replace(stepSpec, doNotAbort), 6);
    EXPECT_EQ(otherSystem.tokens(),
              (std::vector<AtomsVector>{
                  {1, 2}, {1, 4, 4}, {4, 2, 2}, {1, 5, 5, 5}, {5, 2, 2, 2}, {1, 4}, {4, 2}, {1, 5}, {5, 2}}));
  }

  auto system =
      tokenDeduplicationSystem(rules, {{1, 2}}, HypergraphSubstitutionSystem::TokenDeduplication::Alternatives);
  EXPECT_EQ(system.replace(stepSpec, doNotAbort), 6);
  EXPECT_EQ(system.tokens(),
            (std::vector<AtomsVector>{{1, 2}, {1, 4, 4}, {4, 2, 2}, {1, 4, 4, 4}, {4, 2, 2, 2}, {1, 4}, {4, 2}}));
  EXPECT_EQ(system.events()[3].outputTokens, (std::vector<TokenID>{5}));
  EXPECT_EQ(system.events()[4].outputTokens, (std::vector<TokenID>{6}));
  EXPECT_EQ(system.events()[5].inputTokens, (std::vector<TokenID>{3}));
  EXPECT_EQ(system.events()[5].outputTokens, (std::vector<TokenID>{5}));
  EXPECT_EQ(system.events()[6].inputTokens, (std::vector<TokenID>{4}));
  EXPECT_EQ(system.events()[6].outputTokens, (std::vector<TokenID>{6}));

  // The same number of tokens as in one history: 1, 2, 2, 4, 4, 8, 8, 16 for the generations, with both kinds of
  // marked tokens for every second one.
  stepSpec.maxGenerationsLocal = 8;
  EXPECT_EQ(system.replace(stepSpec, doNotAbort), 84);
  EXPECT_EQ(system.tokens().size(), 91);
  auto unfoldedSystem =
      tokenDeduplicationSystem(rules, {{1, 2}}, HypergraphSubstitutionSystem::TokenDeduplication::None);
  EXPECT_EQ(unfoldedSystem.replace(stepSpec, doNotAbort), 510);
  EXPECT_EQ(unfoldedSystem.tokens().size(), 681);
}

TEST(HypergraphSubstitutionSystem, tokenDeduplicationAlternativesSeparation) {
  // The token {1, 4} of the two branches is matched with {4, 2, 2} of the first branch, and with {4, 2, 2, 2} of the
  // second one. {1, 4, 4} and {4, 2, 2, 2} have the same atom after the new atoms of the branches get the same name,
  // but are never matched, because they are tokens of different branches.
  const std::vector<Rule> rules = {
      {{{-1, -2}}, {{-1, -3, -3}, {-3, -2, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2}}, {{-1, -3, -3, -3}, {-3, -2, -2, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2, -2}}, {{-1, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2, -2, -2}}, {{-1, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2, -2}, {-2, -3, -3, -3}}, {{-1, -3}}, EventSelectionFunction::Spacelike},
      {{{-1, -2}, {-2, -3, -3, -3}}, {{-1}}, EventSelectionFunction::Spacelike},
      {{{-1, -2}, {-2, -3, -3}}, {{-3}}, EventSelectionFunction::Spacelike}};
  auto stepSpec = HypergraphSubstitutionSystem::StepSpecification();
  stepSpec.maxGenerationsLocal = 3;

  const auto inputsOfRule = [](const HypergraphSubstitutionSystem& system, const RuleID rule) {
    std::vector<std::vector<TokenID>> result;
    for (const auto& event : system.events()) {
      if (event.rule == rule) result.push_back(event.inputTokens);
    }
    return result;
  };

  auto unfoldedSystem =
      tokenDeduplicationSystem(rules, {{1, 2}}, HypergraphSubstitutionSystem::TokenDeduplication::None);
  EXPECT_EQ(unfoldedSystem.replace(stepSpec, doNotAbort), 16);
  EXPECT_EQ(unfoldedSystem.tokens().size(), 27);
  EXPECT_TRUE(inputsOfRule(unfoldedSystem, 4).empty());
  EXPECT_EQ(inputsOfRule(unfoldedSystem, 5), (std::vector<std::vector<TokenID>>{{7, 4}}));
  EXPECT_EQ(inputsOfRule(unfoldedSystem, 6), (std::vector<std::vector<TokenID>>{{5, 2}}));

  auto system =
      tokenDeduplicationSystem(rules, {{1, 2}}, HypergraphSubstitutionSystem::TokenDeduplication::Alternatives);
  EXPECT_EQ(system.replace(stepSpec, doNotAbort), 12);
  EXPECT_EQ(system.tokens().size(), 17);
  EXPECT_EQ(system.tokens()[1], (AtomsVector{1, 4, 4}));
  EXPECT_EQ(system.tokens()[4], (AtomsVector{4, 2, 2, 2}));
  EXPECT_TRUE(inputsOfRule(system, 4).empty());
  EXPECT_EQ(inputsOfRule(system, 5), (std::vector<std::vector<TokenID>>{{5, 4}}));
  EXPECT_EQ(inputsOfRule(system, 6), (std::vector<std::vector<TokenID>>{{5, 2}}));
}

TEST(HypergraphSubstitutionSystem, tokenDeduplicationAlternativesKeepsDifferentAtoms) {
  // Both new atoms of the second rule cannot get the name of the only new atom of the first one.
  const std::vector<Rule> rules = {{{{-1, -2}}, {{-1, -3}, {-2, -3}}, EventSelectionFunction::Spacelike},
                                   {{{-1, -2}}, {{-1, -3}, {-2, -4}}, EventSelectionFunction::Spacelike}};
  auto system =
      tokenDeduplicationSystem(rules, {{1, 2}}, HypergraphSubstitutionSystem::TokenDeduplication::Alternatives);
  auto stepSpec = HypergraphSubstitutionSystem::StepSpecification();
  stepSpec.maxGenerationsLocal = 1;
  EXPECT_EQ(system.replace(stepSpec, doNotAbort), 2);
  EXPECT_EQ(system.tokens(), (std::vector<AtomsVector>{{1, 2}, {1, 4}, {2, 4}, {2, 5}}));
  EXPECT_EQ(system.events()[2].outputTokens, (std::vector<TokenID>{1, 3}));

  // Tokens of events that can be in one history stay different tokens, even with the same atoms.
  const std::vector<Rule> sameAtomsRules = {{{{-1, -2}}, {{-1}}, EventSelectionFunction::Spacelike}};
  auto sameAtomsSystem = tokenDeduplicationSystem(
      sameAtomsRules, {{1, 2}, {1, 3}}, HypergraphSubstitutionSystem::TokenDeduplication::Alternatives);
  EXPECT_EQ(sameAtomsSystem.replace(stepSpec, doNotAbort), 2);
  EXPECT_EQ(sameAtomsSystem.tokens(), (std::vector<AtomsVector>{{1, 2}, {1, 3}, {1}, {1}}));
}

TEST(HypergraphSubstitutionSystem, tokenDeduplicationAlternativesLoops) {
  auto stepSpec = HypergraphSubstitutionSystem::StepSpecification();
  stepSpec.maxGenerationsLocal = 10;

  // Two events mark the two tokens, and one event removes both marks. The state that the last event returns to is
  // not the state of any single event, so it is only found by going back event by event. With SameContext, the loop
  // is closed after the second round.
  const std::vector<Rule> splitLoopRules = {
      {{{-1, -2}}, {{-1, -2, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2, -2}, {-2, -3, -3}}, {{-1, -2}, {-2, -3}}, EventSelectionFunction::Spacelike}};
  auto sameContextSystem = tokenDeduplicationSystem(
      splitLoopRules, {{1, 2}, {2, 3}}, HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(sameContextSystem.replace(stepSpec, doNotAbort), 6);
  auto splitLoopSystem = tokenDeduplicationSystem(
      splitLoopRules, {{1, 2}, {2, 3}}, HypergraphSubstitutionSystem::TokenDeduplication::Alternatives);
  EXPECT_EQ(splitLoopSystem.replace(stepSpec, doNotAbort), 3);
  EXPECT_EQ(splitLoopSystem.tokens(), (std::vector<AtomsVector>{{1, 2}, {2, 3}, {1, 2, 2}, {2, 3, 3}}));
  EXPECT_EQ(splitLoopSystem.events()[3].inputTokens, (std::vector<TokenID>{2, 3}));
  EXPECT_EQ(splitLoopSystem.events()[3].outputTokens, (std::vector<TokenID>{0, 1}));
  EXPECT_EQ(splitLoopSystem.terminationReason(), HypergraphSubstitutionSystem::TerminationReason::Complete);

  // {4, 4} is made by two events that are never in one history, and the event that reverses it still returns it.
  const std::vector<Rule> rules = {
      {{{-1, -1, -1}}, {{-1, -1}}, EventSelectionFunction::Spacelike},
      {{{-1, -2}}, {{-2, -1}}, EventSelectionFunction::Spacelike},
      {{{-1, -2}, {-1, -2}, {-2, -1}}, {{-2, -2, -2}, {-1, -1}}, EventSelectionFunction::Spacelike}};
  const std::vector<AtomsVector> initialTokens = {{4, 4, 4}, {3, 4}, {3, 4}, {4, 3}};
  auto otherSystem =
      tokenDeduplicationSystem(rules, initialTokens, HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(otherSystem.replace(stepSpec, doNotAbort), 26);
  EXPECT_EQ(otherSystem.tokens().size(), 14);
  auto system =
      tokenDeduplicationSystem(rules, initialTokens, HypergraphSubstitutionSystem::TokenDeduplication::Alternatives);
  EXPECT_EQ(system.replace(stepSpec, doNotAbort), 25);
  EXPECT_EQ(system.tokens().size(), 13);
  EXPECT_EQ(system.terminationReason(), HypergraphSubstitutionSystem::TerminationReason::Complete);

  // A token is split in two halves in one of two ways, and the halves are joined again. Each half has two creators,
  // so the histories of the last event do not have the same events, but all of them start from the first token.
  const std::vector<Rule> joinLoopRules = {
      {{{-1, -2}}, {{-1, -3, -3}, {-3, -2, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2}}, {{-1, -3, -3, -3}, {-3, -2, -2, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2, -2}}, {{-1, -2, -1, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2, -2, -2}}, {{-1, -2, -1, -2}}, EventSelectionFunction::Spacelike},
      {{{-1, -2, -1, -2}, {-2, -3, -2, -3}}, {{-1, -3}}, EventSelectionFunction::Spacelike}};
  auto joinLoopSystem =
      tokenDeduplicationSystem(joinLoopRules, {{1, 2}}, HypergraphSubstitutionSystem::TokenDeduplication::Alternatives);
  EXPECT_EQ(joinLoopSystem.replace(stepSpec, doNotAbort), 7);
  EXPECT_EQ(joinLoopSystem.tokens().size(), 7);
  EXPECT_EQ(joinLoopSystem.events()[7].inputTokens, (std::vector<TokenID>{5, 6}));
  EXPECT_EQ(joinLoopSystem.events()[7].outputTokens, (std::vector<TokenID>{0}));
  EXPECT_EQ(joinLoopSystem.terminationReason(), HypergraphSubstitutionSystem::TerminationReason::Complete);

  // The marked token is made with either of two equal tokens, and what was there before depends on which one it
  // was, so the event that removes the mark does not return to an earlier state.
  const std::vector<Rule> twoCopiesRules = {{{{-1}, {-1, -2}}, {{-1, -2, -2}}, EventSelectionFunction::Spacelike},
                                            {{{-1, -2, -2}}, {{-1}, {-1, -2}}, EventSelectionFunction::Spacelike}};
  auto twoCopiesSystem = tokenDeduplicationSystem(
      twoCopiesRules, {{1}, {1}, {1, 2}}, HypergraphSubstitutionSystem::TokenDeduplication::Alternatives);
  EXPECT_EQ(twoCopiesSystem.replace(stepSpec, doNotAbort), 10);
  EXPECT_EQ(twoCopiesSystem.events()[3].inputTokens, (std::vector<TokenID>{3}));
  EXPECT_EQ(twoCopiesSystem.events()[3].outputTokens, (std::vector<TokenID>{4, 5}));
}

TEST(HypergraphSubstitutionSystem, tokenDeduplicationOnlyMultiwaySpacelike) {
  const std::vector<AtomsVector> initialTokens = {{1, 2}, {2, 3}, {3, 1}};
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  stepSpec.maxGenerationsLocal = 1;

  auto singleHistorySystem =
      tokenDeduplicationSystem({{{{-1, -2}, {-2, -3}}, {{-1, -4}, {-4, -3}}, EventSelectionFunction::Spacelike}},
                               initialTokens,
                               HypergraphSubstitutionSystem::TokenDeduplication::SameContext,
                               1);
  EXPECT_EQ(singleHistorySystem.replace(stepSpec, doNotAbort), 1);
  EXPECT_EQ(singleHistorySystem.tokens().size(), 5);

  auto allEventsSystem =
      tokenDeduplicationSystem({{{{-1, -2}, {-2, -3}}, {{-1, -4}, {-4, -3}}, EventSelectionFunction::All}},
                               initialTokens,
                               HypergraphSubstitutionSystem::TokenDeduplication::SameContext);
  EXPECT_EQ(allEventsSystem.replace(stepSpec, doNotAbort), 3);
  EXPECT_EQ(allEventsSystem.tokens().size(), 9);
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
}  // namespace SetReplace
