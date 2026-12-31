#include "SetSubstitutionSystem.hpp"

#include <gtest/gtest.h>

#include <memory>
#include <optional>
#include <type_traits>
#include <vector>

namespace SetReplace {
namespace {
constexpr auto unlimited = SetSubstitutionSystem::unlimited;
constexpr auto doNotAbort = []() { return false; };

// There is a single pattern without variables, and a rule with one input that matches it.
const auto matching = std::make_shared<TokenPatternMatches>(TokenPatternMatches{{{}}});
const auto notMatching = std::make_shared<TokenPatternMatches>(TokenPatternMatches{{}});

SetSubstitutionSystem createSystem(const std::vector<SetSubstitutionSystem::PatternMatchesPtr>& initialTokens,
                                   const SetSubstitutionSystem::EventSelection& eventSelection) {
  SetSubstitutionSystem result({0}, initialTokens, eventSelection, {});
  result.addRule(0, {{0, {}}});
  return result;
}
}  // namespace

TEST(SetSubstitutionSystem, matchWithoutEvents) {
  auto system = createSystem({matching, matching}, {});
  const Match firstMatch{0, {0}};
  EXPECT_EQ(system.nextMatch(doNotAbort), firstMatch);
  system.deleteMatch(firstMatch);
  EXPECT_EQ(system.nextMatch(doNotAbort), (Match{0, {1}}));
  EXPECT_EQ(system.tokenEventGraph().eventsCount(), 0);
}

TEST(SetSubstitutionSystem, severalEventsForTheSameMatch) {
  const Match match{0, {0}};
  for (const int64_t maxDestroyerEvents : {int64_t{2}, unlimited}) {
    auto system = createSystem({matching}, {unlimited, maxDestroyerEvents});
    for (int i = 0; i < 2; ++i) {
      ASSERT_EQ(system.nextMatch(doNotAbort), match);
      system.addEvent(match, {notMatching});
    }
    if (maxDestroyerEvents == 2) {
      EXPECT_EQ(system.nextMatch(doNotAbort), std::nullopt);
      EXPECT_THROW(system.addEvent(match, {notMatching}), SetSubstitutionSystem::Error);
    } else {
      EXPECT_EQ(system.nextMatch(doNotAbort), match);
      system.deleteMatch(match);
      EXPECT_EQ(system.nextMatch(doNotAbort), std::nullopt);
    }
    EXPECT_EQ(system.tokenEventGraph().eventsCount(), 2);
    EXPECT_EQ(system.tokenEventGraph().tokenCount(), 3);
  }
}

TEST(SetSubstitutionSystem, invalidInitialTokens) {
  // They are invalid even if the limits don't let them be inputs of events.
  for (const SetSubstitutionSystem::EventSelection& eventSelection :
       std::vector<SetSubstitutionSystem::EventSelection>{{}, {0, 1}, {1, 0}}) {
    EXPECT_THROW(createSystem({matching, nullptr}, eventSelection), TokenMatcher::Error);
    EXPECT_THROW(createSystem({matching, std::make_shared<TokenPatternMatches>()}, eventSelection),
                 TokenMatcher::Error);
  }
}

// Otherwise, the events of a system could be changed through a copy of its graph.
static_assert(!std::is_copy_constructible_v<TokenEventGraph> && !std::is_copy_assignable_v<TokenEventGraph>);

TEST(SetSubstitutionSystem, invalidOutputsDoNotChangeAnything) {
  auto system = createSystem({matching}, {unlimited, 1});
  const Match match{0, {0}};
  const auto wrongPatternsCount = std::make_shared<TokenPatternMatches>();
  for (const SetSubstitutionSystem::PatternMatchesPtr& invalid : {{}, wrongPatternsCount}) {
    EXPECT_THROW(system.addEvent(match, {matching, invalid}), TokenMatcher::Error);
    EXPECT_EQ(system.tokenEventGraph().eventsCount(), 0);
    EXPECT_EQ(system.nextMatch(doNotAbort), match);
  }
  system.addEvent(match, {matching});
  EXPECT_EQ(system.nextMatch(doNotAbort), (Match{0, {1}}));
}

TEST(SetSubstitutionSystem, addRulesDuringEvolution) {
  // Any two or three tokens are replaced with a single one. Matches of three tokens go last, so the rule for them can
  // be added once there are no matches of two.
  const auto evolve = [](const bool addAllRulesFirst) {
    SetSubstitutionSystem system({0},
                                 {matching, matching, matching, notMatching},
                                 {2},
                                 {{OrderingFunction::InputCount, OrderingDirection::Normal}});
    system.addRule(0, {{0, {}}, {0, {}}});
    const auto addSecondRule = [&system]() { system.addRule(0, {{0, {}}, {0, {}}, {0, {}}}); };
    if (addAllRulesFirst) addSecondRule();
    bool isSecondRuleAdded = addAllRulesFirst;
    std::vector<Match> result;
    while (true) {
      const auto match = system.nextMatch(doNotAbort);
      if (match) {
        result.push_back(*match);
        system.addEvent(*match, {system.canOutputsBeInputs(*match) ? matching : nullptr});
        system.deleteMatch(*match);
      } else if (!isSecondRuleAdded) {
        addSecondRule();
        isSecondRuleAdded = true;
      } else {
        return result;
      }
    }
  };
  const auto matches = evolve(true);
  EXPECT_EQ(evolve(false), matches);
  EXPECT_EQ(matches.front().inputTokens.size(), 2);
  EXPECT_EQ(matches.back().inputTokens.size(), 3);
}

TEST(SetSubstitutionSystem, outputsThatCannotBeInputs) {
  auto system = createSystem({matching}, {2, 1});
  const Match firstMatch{0, {0}};
  EXPECT_TRUE(system.canOutputsBeInputs(firstMatch));
  system.addEvent(firstMatch, {matching});
  const Match secondMatch{0, {1}};
  EXPECT_EQ(system.nextMatch(doNotAbort), secondMatch);
  EXPECT_FALSE(system.canOutputsBeInputs(secondMatch));
  system.addEvent(secondMatch, {nullptr});
  EXPECT_EQ(system.nextMatch(doNotAbort), std::nullopt);
  EXPECT_EQ(system.tokenEventGraph().tokenCount(), 3);

  const Match matchWithoutInputs{0, {}};
  EXPECT_TRUE(createSystem({}, {}).canOutputsBeInputs(matchWithoutInputs));
  EXPECT_FALSE(createSystem({}, {0, unlimited}).canOutputsBeInputs(matchWithoutInputs));
  EXPECT_FALSE(createSystem({}, {unlimited, 0}).canOutputsBeInputs(matchWithoutInputs));
}
}  // namespace SetReplace
