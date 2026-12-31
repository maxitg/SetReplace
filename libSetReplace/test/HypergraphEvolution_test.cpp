#include "HypergraphEvolution.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <limits>
#include <random>
#include <utility>
#include <vector>

#include "HypergraphSubstitutionSystem.hpp"
#include "Rule.hpp"

namespace SetReplace {
namespace {

constexpr auto unlimited = SetSubstitutionSystem::unlimited;
constexpr auto doNotAbort = []() { return false; };

const OrderingSpec defaultOrderingSpec = {{OrderingFunction::ReverseSortedInputTokenIndices, OrderingDirection::Normal},
                                          {OrderingFunction::InputTokenIndices, OrderingDirection::Normal},
                                          {OrderingFunction::RuleIndex, OrderingDirection::Normal}};

class RandomHypergraphs {
 private:
  std::mt19937 generator_;

 public:
  explicit RandomHypergraphs(const unsigned int seed) : generator_(seed) {}

  // std::uniform_int_distribution gives different numbers with different compilers.
  int number(const int min, const int max) { return min + static_cast<int>(generator_() % (max - min + 1)); }

  // Mostly 2, so that there are enough matches.
  int hyperedgeLength() { return std::vector<int>{1, 2, 2, 2, 3}[number(0, 4)]; }

  // HypergraphSubstitutionSystem only supports connected inputs, so each one has an atom of a previous one.
  std::vector<AtomsVector> connectedInputs() {
    std::vector<AtomsVector> result(number(1, 3));
    AtomsVector usedAtoms;
    for (auto& input : result) {
      if (!usedAtoms.empty()) input.push_back(usedAtoms[number(0, static_cast<int>(usedAtoms.size()) - 1)]);
      const auto length = hyperedgeLength();
      while (static_cast<int>(input.size()) < length) input.push_back(number(-4, -1));
      std::ranges::rotate(input, input.begin() + number(0, length - 1));
      usedAtoms.insert(usedAtoms.end(), input.begin(), input.end());
    }
    return result;
  }

  std::vector<AtomsVector> hypergraph(const int maxSize, const int minAtom, const int maxAtom) {
    std::vector<AtomsVector> result(number(0, maxSize));
    for (auto& hyperedge : result) {
      const auto length = hyperedgeLength();
      for (int i = 0; i < length; ++i) {
        const auto atom = number(minAtom, maxAtom);
        hyperedge.push_back(atom == 0 ? 1 : atom);
      }
    }
    return result;
  }
};

void expectSameEvents(const std::vector<Event>& actual, const std::vector<Event>& expected) {
  ASSERT_EQ(actual.size(), expected.size());
  for (size_t i = 0; i < actual.size(); ++i) {
    ASSERT_EQ(actual[i].rule, expected[i].rule);
    ASSERT_EQ(actual[i].inputTokens, expected[i].inputTokens);
    ASSERT_EQ(actual[i].outputTokens, expected[i].outputTokens);
    ASSERT_EQ(actual[i].generation, expected[i].generation);
  }
}
}  // namespace

TEST(HypergraphEvolution, sameAsHypergraphSubstitutionSystem) {
  size_t eventsCount = 0;
  for (unsigned int seed = 0; seed < 3000; ++seed) {
    RandomHypergraphs random(seed);

    std::vector<HypergraphEvolution::Rule> rules(random.number(1, 3));
    for (auto& rule : rules) {
      rule.inputs = random.connectedInputs();
      rule.outputs = random.hypergraph(3, -5, 0);
      // Sometimes, use a specific atom instead of a variable. Atom 4 is not in the initial state.
      if (random.number(0, 3) == 0) {
        const Atom variable = random.number(-4, -1);
        const Atom atom = random.number(3, 4);
        for (auto* hyperedges : {&rule.inputs, &rule.outputs}) {
          for (auto& hyperedge : *hyperedges) std::ranges::replace(hyperedge, variable, atom);
        }
      }
    }
    const auto initialTokens = random.hypergraph(10, 1, 3);
    const SetSubstitutionSystem::EventSelection eventSelection = {
        random.number(0, 1) == 0 ? unlimited : random.number(0, 4),
        std::vector<int64_t>{0, 1, 1, 1, 2, 2, unlimited, unlimited}[random.number(0, 7)],
        random.number(0, 3) > 0};
    auto orderingSpec = defaultOrderingSpec;
    if (random.number(0, 1) == 0) orderingSpec[0].first = OrderingFunction::SortedInputTokenIndices;
    if (random.number(0, 3) == 0) {
      orderingSpec.insert(orderingSpec.begin(), {OrderingFunction::InputCount, OrderingDirection::Normal});
    }
    for (auto& functionAndDirection : orderingSpec) {
      if (random.number(0, 3) == 0) functionAndDirection.second = OrderingDirection::Reverse;
    }
    const int64_t maxEvents = random.number(1, 20);

    std::vector<Rule> expectedRules;
    for (const auto& [inputs, outputs] : rules) {
      expectedRules.push_back(
          {inputs,
           outputs,
           eventSelection.onlySpacelike ? EventSelectionFunction::Spacelike : EventSelectionFunction::All});
    }
    HypergraphSubstitutionSystem expected(expectedRules,
                                          initialTokens,
                                          eventSelection.maxDestroyerEvents,
                                          orderingSpec,
                                          HypergraphMatcher::EventDeduplication::None);
    HypergraphSubstitutionSystem::StepSpecification stepSpec;
    stepSpec.maxEvents = maxEvents;
    stepSpec.maxGenerationsLocal = eventSelection.maxGeneration;
    const auto expectedCount = expected.replace(stepSpec, doNotAbort);

    HypergraphEvolution actual(rules, initialTokens, eventSelection, orderingSpec);
    // Do it in two parts to check that evolutions can be continued.
    const auto firstCount = actual.evolve(maxEvents / 2, doNotAbort);
    ASSERT_EQ(firstCount + actual.evolve(maxEvents - maxEvents / 2, doNotAbort), expectedCount) << "seed " << seed;
    ASSERT_EQ(actual.tokens(), expected.tokens()) << "seed " << seed;
    ASSERT_NO_FATAL_FAILURE(expectSameEvents(actual.events(), expected.events())) << "seed " << seed;
    eventsCount += expectedCount;
  }
  EXPECT_GT(eventsCount, 5000);
}

TEST(HypergraphEvolution, disconnectedInputs) {
  HypergraphEvolution evolution(
      {{{{-1}, {-2, -3}}, {{-1, -2, -3}}}}, {{1}, {2}, {3, 4}, {5, 6}}, {}, defaultOrderingSpec);
  EXPECT_EQ(evolution.evolve(unlimited, doNotAbort), 4);
  const std::vector<AtomsVector> expectedTokens = {
      {1}, {2}, {3, 4}, {5, 6}, {1, 3, 4}, {2, 3, 4}, {1, 5, 6}, {2, 5, 6}};
  EXPECT_EQ(evolution.tokens(), expectedTokens);
}

TEST(HypergraphEvolution, noInputs) {
  // Nothing has a single match in any state. Limits only apply to tokens, and there are none in it.
  const std::vector<HypergraphEvolution::Rule> rules = {{{}, {{-1}}}, {{{-1}}, {}}};
  for (const SetSubstitutionSystem::EventSelection& eventSelection :
       std::vector<SetSubstitutionSystem::EventSelection>{{0, unlimited}, {unlimited, 0}}) {
    EXPECT_EQ(HypergraphEvolution(rules, {}, eventSelection, {}).evolve(unlimited, doNotAbort), 1);
  }
  HypergraphEvolution evolution(rules, {{1}}, {}, defaultOrderingSpec);
  EXPECT_EQ(evolution.evolve(unlimited, doNotAbort), 3);
  EXPECT_EQ(evolution.tokens(), (std::vector<AtomsVector>{{1}, {2}}));
}

TEST(HypergraphEvolution, emptyHyperedges) {
  HypergraphEvolution evolution({{{{}, {-1}}, {{}, {-2}}}}, {{1}, {}}, {unlimited, 1}, defaultOrderingSpec);
  EXPECT_EQ(evolution.evolve(2, doNotAbort), 2);
  EXPECT_EQ(evolution.tokens(), (std::vector<AtomsVector>{{1}, {}, {}, {2}, {}, {3}}));
}

TEST(HypergraphEvolution, noRulesOrTokens) {
  EXPECT_EQ(HypergraphEvolution({}, {{1}}, {}, {}).evolve(unlimited, doNotAbort), 0);
  EXPECT_EQ(HypergraphEvolution({{{{-1}}, {}}}, {}, {}, {}).evolve(unlimited, doNotAbort), 0);
}

TEST(HypergraphEvolution, largeVariableNames) {
  constexpr auto smallestAtom = std::numeric_limits<Atom>::min();
  constexpr Atom sameLowerBitsAsMinusOne = -1 - (Atom{1} << 32);
  HypergraphEvolution evolution(
      {{{{-1, sameLowerBitsAsMinusOne}, {smallestAtom, -1}}, {{smallestAtom}}}}, {{1, 2}, {3, 1}}, {}, {});
  EXPECT_EQ(evolution.evolve(unlimited, doNotAbort), 1);
  EXPECT_EQ(evolution.tokens(), (std::vector<AtomsVector>{{1, 2}, {3, 1}, {3}}));
}

TEST(HypergraphEvolution, abort) {
  HypergraphEvolution evolution({{{{-1, -2}}, {{-1, -3}, {-3, -2}}}}, {{1, 1}}, {unlimited, 1}, defaultOrderingSpec);
  int eventsCount = 0;
  const auto abortAfter10Events = [&eventsCount]() { return ++eventsCount > 10; };
  EXPECT_THROW(evolution.evolve(unlimited, abortAfter10Events), TokenMatcher::Error);
  EXPECT_EQ(evolution.events().size(), 11);  // with the initial event
  EXPECT_EQ(evolution.evolve(5, doNotAbort), 5);
}

TEST(HypergraphEvolution, abortWhileMatching) {
  const auto createEvolution = []() {
    // All 600 pairs match, so finding the first one in this order takes many steps.
    return HypergraphEvolution({{{{-1}, {-2}}, {}}},
                               std::vector<AtomsVector>(25, {1}),
                               {},
                               {{OrderingFunction::InputTokenIndices, OrderingDirection::Reverse}});
  };
  auto evolution = createEvolution();
  int abortChecksCount = 0;
  EXPECT_THROW(evolution.evolve(unlimited, [&abortChecksCount]() { return ++abortChecksCount > 2; }),
               TokenMatcher::Error);
  EXPECT_EQ(evolution.events().size(), 1);
  EXPECT_EQ(evolution.evolve(unlimited, doNotAbort), 600);

  auto expected = createEvolution();
  expected.evolve(unlimited, doNotAbort);
  expectSameEvents(evolution.events(), expected.events());
}

TEST(HypergraphEvolution, invalidAtoms) {
  EXPECT_THROW(HypergraphEvolution({}, {{0}}, {}, {}), HypergraphEvolution::Error);
  EXPECT_THROW(HypergraphEvolution({{{{0}}, {}}}, {{1}}, {}, {}), HypergraphEvolution::Error);
  EXPECT_THROW(HypergraphEvolution({{{{-1}}, {{0}}}}, {{1}}, {}, {}), HypergraphEvolution::Error);
  constexpr auto largestAtom = std::numeric_limits<Atom>::max();
  HypergraphEvolution evolution({{{{-1}}, {{-2}}}}, {{largestAtom}}, {}, {});
  EXPECT_THROW(evolution.evolve(1, doNotAbort), HypergraphEvolution::Error);
}
}  // namespace SetReplace
