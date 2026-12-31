#include "TokenMatcher.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <compare>
#include <functional>
#include <limits>
#include <map>
#include <memory>
#include <optional>
#include <random>
#include <utility>
#include <vector>

namespace SetReplace {
namespace {

constexpr auto doNotAbort = []() { return false; };

/** @brief Tries all sequences of tokens every time a match is checked.
 */
class BruteForceMatcher {
 private:
  OrderingSpec orderingSpec_;
  TokenMatcher::TokensCompatibleFunc tokensCompatible_;
  std::vector<std::pair<RuleID, std::vector<TokenMatcher::RuleInput>>> rules_;
  std::map<TokenID, TokenPatternMatches> tokens_;
  std::vector<Match> deletedMatches_;

 public:
  BruteForceMatcher(OrderingSpec orderingSpec, TokenMatcher::TokensCompatibleFunc tokensCompatible)
      : orderingSpec_(std::move(orderingSpec)), tokensCompatible_(std::move(tokensCompatible)) {
    orderingSpec_.emplace_back(OrderingFunction::InputTokenIndices, OrderingDirection::Normal);
    orderingSpec_.emplace_back(OrderingFunction::RuleIndex, OrderingDirection::Normal);
  }

  void addRule(const RuleID ruleID, const std::vector<TokenMatcher::RuleInput>& inputs) {
    rules_.emplace_back(ruleID, inputs);
  }
  void addToken(const TokenID token, const TokenPatternMatches& patternMatches) { tokens_[token] = patternMatches; }
  void removeToken(const TokenID token) { tokens_.erase(token); }
  void deleteMatch(const Match& match) { deletedMatches_.push_back(match); }

  /** @brief Whether the match (or its absence) is what TokenMatcher::nextMatch can yield.
   */
  bool canBeNext(const std::optional<Match>& match) const {
    bool isFound = !match;
    bool isFirst = true;
    for (const auto& [id, inputs] : rules_) {
      forEachMatch(inputs, {}, {}, [&, id = id](const std::vector<TokenID>& tokens) {
        const Match otherMatch{id, tokens};
        if (std::ranges::find(deletedMatches_, otherMatch) != deletedMatches_.end()) return;
        isFound = isFound || otherMatch == *match;
        isFirst = isFirst && match && !isBefore(otherMatch, *match);
      });
    }
    return isFound && isFirst;
  }

 private:
  void forEachMatch(const std::vector<TokenMatcher::RuleInput>& inputs,
                    const std::vector<TokenID>& tokens,
                    const std::map<int, ValueID>& values,
                    const std::function<void(const std::vector<TokenID>&)>& function) const {
    if (tokens.size() == inputs.size()) return function(tokens);
    const auto& [pattern, variables] = inputs[tokens.size()];
    for (const auto& [token, patternMatches] : tokens_) {
      if (!std::ranges::all_of(tokens, [&, token = token](const TokenID otherToken) {
            return otherToken != token && tokensCompatible_(otherToken, token);
          })) {
        continue;
      }
      for (const auto& tokenValues : patternMatches[pattern]) {
        auto newValues = values;
        bool isMatching = true;
        for (size_t i = 0; i < variables.size(); ++i) {
          if (tokenValues[i] == anyValue) continue;
          isMatching = isMatching && newValues.emplace(variables[i], tokenValues[i]).first->second == tokenValues[i];
        }
        if (!isMatching) continue;
        auto newTokens = tokens;
        newTokens.push_back(token);
        forEachMatch(inputs, newTokens, newValues, function);
      }
    }
  }

  bool isBefore(const Match& a, const Match& b) const {
    for (const auto& [function, direction] : orderingSpec_) {
      if (function == OrderingFunction::Any) return false;
      const auto comparison = compare(a, b, function);
      if (comparison != 0) return direction == OrderingDirection::Normal ? comparison < 0 : comparison > 0;
    }
    return false;
  }

  static std::strong_ordering compare(Match a, Match b, const OrderingFunction function) {
    if (function == OrderingFunction::RuleIndex) return a.rule <=> b.rule;
    if (function == OrderingFunction::InputCount) return a.inputTokens.size() <=> b.inputTokens.size();
    for (auto* tokens : {&a.inputTokens, &b.inputTokens}) {
      if (function != OrderingFunction::InputTokenIndices) std::ranges::sort(*tokens);
      if (function == OrderingFunction::ReverseSortedInputTokenIndices) std::ranges::reverse(*tokens);
    }
    return a.inputTokens <=> b.inputTokens;
  }
};

class RandomGenerator {
 private:
  std::mt19937 generator_;

 public:
  explicit RandomGenerator(const unsigned int seed) : generator_(seed) {}

  // std::uniform_int_distribution gives different numbers with different compilers.
  int number(const int min, const int max) { return min + static_cast<int>(generator_() % (max - min + 1)); }
};
}  // namespace

TEST(TokenMatcher, randomRulesAndTokens) {
  constexpr auto Normal = OrderingDirection::Normal;
  constexpr auto Reverse = OrderingDirection::Reverse;
  const std::vector<OrderingSpec> orderingSpecs = {
      {},
      {{OrderingFunction::SortedInputTokenIndices, Normal}},
      {{OrderingFunction::SortedInputTokenIndices, Reverse}},
      {{OrderingFunction::ReverseSortedInputTokenIndices, Normal}},
      {{OrderingFunction::ReverseSortedInputTokenIndices, Reverse}},
      {{OrderingFunction::InputTokenIndices, Reverse}},
      {{OrderingFunction::RuleIndex, Normal}, {OrderingFunction::ReverseSortedInputTokenIndices, Normal}},
      {{OrderingFunction::RuleIndex, Reverse}, {OrderingFunction::SortedInputTokenIndices, Reverse}},
      {{OrderingFunction::Any, Normal}, {OrderingFunction::ReverseSortedInputTokenIndices, Reverse}},
      {{OrderingFunction::RuleIndex, Normal}, {OrderingFunction::Any, Normal}},
      {{OrderingFunction::InputCount, Normal}, {OrderingFunction::SortedInputTokenIndices, Normal}},
      {{OrderingFunction::InputCount, Reverse}, {OrderingFunction::ReverseSortedInputTokenIndices, Reverse}}};

  int matchesCount = 0;
  for (unsigned int seed = 0; seed < 2000; ++seed) {
    RandomGenerator random(seed);
    const auto& orderingSpec = orderingSpecs[seed % orderingSpecs.size()];
    const auto tokensCompatible = [seed](const TokenID a, const TokenID b) {
      return (std::min(a, b) * 7 + std::max(a, b) * 3 + seed) % 5 != 0;
    };

    const std::vector<size_t> patternVariableCounts = {0, 1, 2};
    TokenMatcher matcher(patternVariableCounts, orderingSpec, tokensCompatible);
    BruteForceMatcher bruteForceMatcher(orderingSpec, tokensCompatible);

    std::vector<TokenID> tokens;
    TokenID nextToken = 0;
    const auto addRandomRule = [&](const RuleID rule) {
      std::vector<TokenMatcher::RuleInput> inputs(random.number(0, 3));
      for (auto& input : inputs) {
        input.pattern = random.number(0, 2);
        for (size_t i = 0; i < patternVariableCounts[input.pattern]; ++i)
          input.variables.push_back(random.number(0, 3));
      }
      matcher.addRule(rule, inputs);
      bruteForceMatcher.addRule(rule, inputs);
    };
    // Some of these have the same ID.
    for (int i = random.number(1, 3); i > 0; --i) addRandomRule(random.number(0, 1));

    for (int step = 0; step < 40; ++step) {
      const auto action = random.number(0, 19);
      if (action == 0) {
        addRandomRule(step + 2);
      } else if (action <= 7) {
        TokenPatternMatches patternMatches;
        for (const auto variablesCount : patternVariableCounts) {
          auto& ways = patternMatches.emplace_back(random.number(0, 2));
          for (auto& way : ways) {
            for (size_t i = 0; i < variablesCount; ++i) way.push_back(random.number(anyValue, 3));
          }
        }
        matcher.addToken(nextToken, std::make_shared<TokenPatternMatches>(patternMatches));
        bruteForceMatcher.addToken(nextToken, patternMatches);
        tokens.push_back(nextToken);
        nextToken += random.number(1, 2);  // IDs don't have to be consecutive
      } else if (action <= 10 && !tokens.empty()) {
        const auto tokenIterator = tokens.begin() + random.number(0, static_cast<int>(tokens.size()) - 1);
        matcher.removeToken(*tokenIterator);
        bruteForceMatcher.removeToken(*tokenIterator);
        tokens.erase(tokenIterator);
      } else {
        const auto match = matcher.nextMatch(doNotAbort);
        ASSERT_TRUE(bruteForceMatcher.canBeNext(match)) << "seed " << seed << ", step " << step;
        // Matches stay the first ones until they are deleted.
        if (!match || random.number(0, 3) == 0) continue;
        ++matchesCount;
        matcher.deleteMatch(*match);
        bruteForceMatcher.deleteMatch(*match);
      }
    }
  }
  EXPECT_GT(matchesCount, 10000);
}

TEST(TokenMatcher, sameRuleIDs) {
  // Both rules match each token.
  TokenMatcher matcher({0, 0}, {});
  matcher.addRule(0, {{0, {}}});
  matcher.addRule(0, {{1, {}}});
  const auto patternMatches = std::make_shared<TokenPatternMatches>(TokenPatternMatches{{{}}, {{}}});
  for (TokenID token = 0; token < 3; ++token) matcher.addToken(token, patternMatches);
  for (TokenID token = 0; token < 3; ++token) {
    const auto match = matcher.nextMatch(doNotAbort);
    ASSERT_EQ(match, (Match{0, {token}}));
    matcher.deleteMatch(*match);
  }
  EXPECT_EQ(matcher.nextMatch(doNotAbort), std::nullopt);
}

TEST(TokenMatcher, abort) {
  // 100 tokens have 100 * 99 matches to this rule, and all of them are needed to find the first one in this order.
  TokenMatcher matcher({0}, {});
  matcher.addRule(0, {{0, {}}, {0, {}}});
  const auto patternMatches = std::make_shared<TokenPatternMatches>(TokenPatternMatches{{{}}});
  for (TokenID token = 0; token < 100; ++token) matcher.addToken(token, patternMatches);

  int abortChecksCount = 0;
  EXPECT_THROW(matcher.nextMatch([&abortChecksCount]() { return ++abortChecksCount == 10; }), TokenMatcher::Error);

  // The matches found before the abort are not lost or repeated.
  for (TokenID first = 0; first < 100; ++first) {
    for (TokenID second = 0; second < 100; ++second) {
      if (first == second) continue;
      const auto match = matcher.nextMatch(doNotAbort);
      ASSERT_EQ(match, (Match{0, {first, second}}));
      matcher.deleteMatch(*match);
    }
  }
  EXPECT_EQ(matcher.nextMatch(doNotAbort), std::nullopt);
}

TEST(TokenMatcher, matchesOfRemovedTokens) {
  // Counts how many times an abort can be requested while getting the next match, i.e., how long it takes.
  const auto abortChecksCount = [](TokenMatcher* matcher, const Match& expectedMatch) {
    int result = 0;
    EXPECT_EQ(matcher->nextMatch([&result]() {
      ++result;
      return false;
    }),
              expectedMatch);
    return result;
  };
  const auto patternMatches = std::make_shared<TokenPatternMatches>(TokenPatternMatches{{{}}});

  TokenMatcher matcher({0}, {});
  matcher.addRule(0, {{0, {}}, {0, {}}});
  for (TokenID token = 0; token < 300; ++token) matcher.addToken(token, patternMatches);
  EXPECT_EQ(matcher.nextMatch(doNotAbort), (Match{0, {0, 1}}));

  // The first match stays, and all other ones are deleted, which can be aborted.
  for (TokenID token = 2; token < 300; ++token) matcher.removeToken(token);
  EXPECT_THROW(matcher.nextMatch([]() { return true; }), TokenMatcher::Error);
  EXPECT_GT(abortChecksCount(&matcher, {0, {0, 1}}), 100);
  EXPECT_LT(abortChecksCount(&matcher, {0, {0, 1}}), 2);

  for (TokenID token = 300; token < 600; ++token) matcher.addToken(token, patternMatches);
  EXPECT_EQ(matcher.nextMatch(doNotAbort), (Match{0, {0, 1}}));
  EXPECT_LT(abortChecksCount(&matcher, {0, {0, 1}}), 2);

  // Matches from aborted searches are deleted as well.
  for (TokenID token = 600; token < 1600; ++token) {
    matcher.addToken(token, patternMatches);
    EXPECT_THROW(matcher.nextMatch([]() { return true; }), TokenMatcher::Error);
    matcher.removeToken(token);
  }
  for (TokenID token = 2; token < 600; ++token) matcher.removeToken(token);
  EXPECT_LT(abortChecksCount(&matcher, {0, {0, 1}}), 1000);
}

TEST(TokenMatcher, manyTokensInOrder) {
  // This only finishes if the time does not depend on the number of tokens that are not matched yet.
  constexpr TokenID tokensCount = 200000;
  for (const auto& function :
       {OrderingFunction::SortedInputTokenIndices, OrderingFunction::ReverseSortedInputTokenIndices}) {
    TokenMatcher matcher({0}, {{function, OrderingDirection::Normal}});
    matcher.addRule(0, {{0, {}}, {0, {}}});
    const auto patternMatches = std::make_shared<TokenPatternMatches>(TokenPatternMatches{{{}}});
    for (TokenID token = 0; token < tokensCount; ++token) matcher.addToken(token, patternMatches);
    for (TokenID token = 0; token < tokensCount; token += 2) {
      ASSERT_EQ(matcher.nextMatch(doNotAbort), (Match{0, {token, token + 1}}));
      matcher.removeToken(token);
      matcher.removeToken(token + 1);
    }
    ASSERT_EQ(matcher.nextMatch(doNotAbort), std::nullopt);
  }
}

TEST(TokenMatcher, onlySearchesWhenNeeded) {
  // The oldest or the newest tokens are the next match, so there is no need to look at most of the other tokens. Tokens
  // that don't match anything should not change that.
  const auto matching = std::make_shared<TokenPatternMatches>(TokenPatternMatches{{{}}});
  const auto notMatching = std::make_shared<TokenPatternMatches>(TokenPatternMatches{{}});
  for (const size_t inputsCount : {2, 3}) {
    for (const auto& function :
         {OrderingFunction::SortedInputTokenIndices, OrderingFunction::ReverseSortedInputTokenIndices}) {
      for (const auto& direction : {OrderingDirection::Normal, OrderingDirection::Reverse}) {
        int pairsCount = 0;
        TokenMatcher matcher({0}, {{function, direction}}, [&pairsCount](const TokenID, const TokenID) {
          ++pairsCount;
          return true;
        });
        matcher.addRule(0, std::vector<TokenMatcher::RuleInput>(inputsCount, {0, {}}));
        std::vector<TokenID> matchingTokens;
        for (TokenID token = 0; token < 200; ++token) {
          const bool isMatching = token % 2 == 1;
          matcher.addToken(token, isMatching ? matching : notMatching);
          if (isMatching) matchingTokens.push_back(token);
        }
        const auto expectedTokens =
            direction == OrderingDirection::Normal
                ? std::vector<TokenID>(matchingTokens.begin(), matchingTokens.begin() + inputsCount)
                : std::vector<TokenID>(matchingTokens.end() - inputsCount, matchingTokens.end());
        ASSERT_EQ(matcher.nextMatch(doNotAbort), (Match{0, expectedTokens}));
        // There are 9900 pairs, and 970,200 sequences of 3 tokens. The newest tokens are matched with all other
        // ones.
        const int maxPairsCount = direction == OrderingDirection::Normal ? 100 : (inputsCount == 2 ? 2000 : 1000000);
        EXPECT_LT(pairsCount, maxPairsCount);
      }
    }
  }
}

TEST(TokenMatcher, onlySearchesUntilAnyMatchIsFound) {
  int pairsCount = 0;
  TokenMatcher matcher(
      {0}, {{OrderingFunction::Any, OrderingDirection::Normal}}, [&pairsCount](const TokenID, const TokenID) {
        ++pairsCount;
        return true;
      });
  for (const RuleID rule : {0, 1}) matcher.addRule(rule, {{0, {}}, {0, {}}});
  constexpr TokenID tokensCount = 200;
  for (TokenID token = 0; token < tokensCount; ++token) {
    matcher.addToken(token, std::make_shared<TokenPatternMatches>(TokenPatternMatches{{{}}}));
  }
  EXPECT_TRUE(matcher.nextMatch(doNotAbort));
  EXPECT_LT(pairsCount, 100);

  // Still, all matches of both rules are eventually found.
  int matchesCount = 0;
  while (const auto match = matcher.nextMatch(doNotAbort)) {
    ++matchesCount;
    matcher.deleteMatch(*match);
  }
  EXPECT_EQ(matchesCount, 2 * tokensCount * (tokensCount - 1));
}

TEST(TokenMatcher, onlySearchesWhenNeededForDifferentInputs) {
  // {{x}, {x, y}, {x, z}}, where the oldest tokens only match the first input.
  int pairsCount = 0;
  TokenMatcher matcher({1, 2},
                       {{OrderingFunction::SortedInputTokenIndices, OrderingDirection::Normal}},
                       [&pairsCount](const TokenID, const TokenID) {
                         ++pairsCount;
                         return true;
                       });
  matcher.addRule(0, {{0, {0}}, {1, {0, 1}}, {1, {0, 2}}});
  const auto create = [](const TokenPatternMatches& value) { return std::make_shared<TokenPatternMatches>(value); };
  for (TokenID token = 0; token < 2; ++token) matcher.addToken(token, create({{{token}}, {}}));
  for (TokenID token = 2; token < 200; ++token) matcher.addToken(token, create({{}, {{token % 2, token}}}));
  ASSERT_EQ(matcher.nextMatch(doNotAbort), (Match{0, {0, 2, 4}}));
  EXPECT_LT(pairsCount, 100);
}

TEST(TokenMatcher, newerTokensDontAffectSearches) {
  // {{x}, {x, y}, {y, x, x}}. There are many {x, y}, and almost all {y, x, x} are newer than all {x}, so {y, x, x}
  // should be matched before {x, y}.
  constexpr TokenID tokensCount = 1000;
  int pairsCount = 0;
  TokenMatcher matcher({1, 2, 2},
                       {{OrderingFunction::ReverseSortedInputTokenIndices, OrderingDirection::Normal}},
                       [&pairsCount](const TokenID, const TokenID) {
                         ++pairsCount;
                         return true;
                       });
  matcher.addRule(0, {{0, {0}}, {1, {0, 1}}, {2, {1, 0}}});
  TokenID token = 0;
  const auto addToken = [&](const PatternID pattern, const std::vector<ValueID>& values) {
    TokenPatternMatches patternMatches(3);
    patternMatches[pattern] = {values};
    matcher.addToken(token++, std::make_shared<TokenPatternMatches>(patternMatches));
  };
  for (ValueID y = 0; y < tokensCount; ++y) addToken(1, {0, y});
  addToken(2, {tokensCount, 0});
  for (ValueID y = 0; y < tokensCount; ++y) addToken(0, {0});
  for (ValueID y = tokensCount + 1; y < 2 * tokensCount; ++y) addToken(2, {y, 0});
  EXPECT_EQ(matcher.nextMatch(doNotAbort), std::nullopt);
  EXPECT_LT(pairsCount, 10 * tokensCount);
}

TEST(TokenMatcher, longPath) {
  // {{x, y}, {y, z}} needs to find edges both by the first and by the second vertex. Edges are only compared with their
  // neighbors, so finding all matches does not take long enough to check for aborts many times.
  constexpr TokenID tokensCount = 2000;
  TokenMatcher matcher({2}, {});
  matcher.addRule(0, {{0, {0, 1}}, {0, {1, 2}}});
  for (TokenID token = 0; token < tokensCount; ++token) {
    matcher.addToken(token, std::make_shared<TokenPatternMatches>(TokenPatternMatches{{{token, token + 1}}}));
  }
  int abortChecksCount = 0;
  const auto countAbortChecks = [&abortChecksCount]() {
    ++abortChecksCount;
    return false;
  };
  for (TokenID token = 0; token < tokensCount - 1; ++token) {
    const Match expectedMatch{0, {token, token + 1}};
    ASSERT_EQ(matcher.nextMatch(countAbortChecks), expectedMatch);
    matcher.deleteMatch(expectedMatch);
  }
  EXPECT_EQ(matcher.nextMatch(countAbortChecks), std::nullopt);
  EXPECT_LT(abortChecksCount, 100);
}

TEST(TokenMatcher, invalidRulesAndTokens) {
  TokenMatcher matcher({1}, {});
  EXPECT_THROW(matcher.addRule(0, {{1, {0}}}), TokenMatcher::Error);     // unknown pattern
  EXPECT_THROW(matcher.addRule(0, {{0, {0, 1}}}), TokenMatcher::Error);  // wrong number of variables
  EXPECT_THROW(matcher.addRule(0, {{0, {-1}}}), TokenMatcher::Error);    // negative index

  const auto create = [](const TokenPatternMatches& value) { return std::make_shared<TokenPatternMatches>(value); };
  EXPECT_THROW(matcher.addToken(0, nullptr), TokenMatcher::Error);
  EXPECT_THROW(matcher.addToken(0, create({})), TokenMatcher::Error);          // wrong number of patterns
  EXPECT_THROW(matcher.addToken(0, create({{{1, 2}}})), TokenMatcher::Error);  // wrong number of values
  matcher.addToken(5, create({{{1}}}));
  EXPECT_THROW(matcher.addToken(5, create({{{1}}})), TokenMatcher::Error);  // not larger than the previous ID
  EXPECT_THROW(matcher.addToken(std::numeric_limits<TokenID>::max(), create({{{1}}})), TokenMatcher::Error);
}

TEST(TokenMatcher, invalidOrderingSpec) {
  EXPECT_THROW(TokenMatcher({}, {{OrderingFunction::Last, OrderingDirection::Normal}}), OrderingSpecError);
  EXPECT_THROW(TokenMatcher({}, {{OrderingFunction::First, OrderingDirection::Last}}), OrderingSpecError);
}
}  // namespace SetReplace
