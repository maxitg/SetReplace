#include "TokenMatcher.hpp"

#include <algorithm>
#include <array>
#include <compare>
#include <functional>
#include <limits>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <unordered_map>
#include <utility>
#include <vector>

namespace SetReplace {
namespace {
using OrderingFunction = HypergraphMatcher::OrderingFunction;
using OrderingDirection = HypergraphMatcher::OrderingDirection;

/** @brief Numbers that are compared lexicographically to order matches.
 */
using OrderingKey = std::vector<int64_t>;

class MatchOrdering {
 private:
  HypergraphMatcher::OrderingSpec orderingSpec_;

  // Ends each list of tokens in a key, so that shorter lists go first regardless of what is next in the key.
  static constexpr int64_t endOfTokens = -1;

  static void append(const std::vector<int64_t>& numbers, const OrderingDirection direction, OrderingKey* key) {
    for (const auto number : numbers) key->push_back(direction == OrderingDirection::Normal ? number : -number);
  }

 public:
  explicit MatchOrdering(HypergraphMatcher::OrderingSpec orderingSpec) : orderingSpec_(std::move(orderingSpec)) {
    for (const auto& [function, direction] : orderingSpec_) {
      if (function < OrderingFunction::First || function >= OrderingFunction::Last) {
        throw HypergraphMatcher::Error::InvalidOrderingFunction;
      } else if (direction < OrderingDirection::First || direction >= OrderingDirection::Last) {
        throw HypergraphMatcher::Error::InvalidOrderingDirection;
      }
    }
    orderingSpec_.emplace_back(OrderingFunction::InputTokenIndices, OrderingDirection::Normal);
    orderingSpec_.emplace_back(OrderingFunction::RuleIndex, OrderingDirection::Normal);
  }

  OrderingKey key(const Match& match) const {
    OrderingKey result;
    for (const auto& [function, direction] : orderingSpec_) {
      std::vector<int64_t> numbers;
      if (function == OrderingFunction::RuleIndex) {
        numbers = {match.rule};
      } else if (function != OrderingFunction::Any) {
        numbers = match.inputTokens;
        if (function == OrderingFunction::SortedInputTokenIndices) {
          std::ranges::sort(numbers);
        } else if (function == OrderingFunction::ReverseSortedInputTokenIndices) {
          std::ranges::sort(numbers, std::greater<>());
        }
        numbers.push_back(endOfTokens);
      }
      append(numbers, direction, &result);
    }
    return result;
  }

  /** @brief Beginning of a key that is not larger than the key of any match of the rule to newestToken and older
   * tokens.
   */
  OrderingKey lowerBound(const RuleID rule,
                         const size_t inputsCount,
                         const TokenID oldestToken,
                         const TokenID newestToken) const {
    OrderingKey result;
    const auto olderTokensCount = static_cast<TokenID>(inputsCount) - 1;
    for (const auto& [function, direction] : orderingSpec_) {
      if (function == OrderingFunction::Any) {
        continue;
      } else if (function == OrderingFunction::RuleIndex) {
        append({rule}, direction, &result);
        continue;
      } else if (function == OrderingFunction::ReverseSortedInputTokenIndices) {
        append({newestToken}, direction, &result);
      } else if (function == OrderingFunction::SortedInputTokenIndices) {
        std::vector<int64_t> tokens;
        if (direction == OrderingDirection::Normal) {
          for (TokenID i = 0; i < olderTokensCount; ++i) tokens.push_back(oldestToken + i);
          tokens.push_back(newestToken);
        } else {
          tokens.push_back(newestToken - olderTokensCount);
        }
        append(tokens, direction, &result);
      }
      // The keys are only known up to here.
      break;
    }
    return result;
  }
};
}  // namespace

class TokenMatcher::Implementation {
 private:
  struct Rule {
    RuleID id;
    std::vector<RuleInput> inputs;
    size_t variablesCount;
  };

  /** @brief A token and one of the ways it matches a pattern.
   */
  struct Candidate {
    TokenID token;
    size_t way;
  };

  /** @brief Candidates sorted by tokens.
   * @details Removed tokens are only erased once there are more of them than of the other ones, so that it takes O(1)
   * on average to remove a token even if the list is long.
   */
  struct CandidateList {
    std::vector<Candidate> candidates;
    size_t removedCount = 0;
  };

  struct VariableIndex {
    std::unordered_map<ValueID, CandidateList> candidatesByValue;
    CandidateList anyValueCandidates;
  };

  struct PatternIndex {
    CandidateList allCandidates;
    std::vector<VariableIndex> variables;
  };

  /** @brief A search for all matches of a rule to a token and tokens older than it.
   */
  struct Search {
    OrderingKey lowerBound;
    TokenID newestToken;
    size_t ruleIndex;

    std::strong_ordering operator<=>(const Search&) const = default;
  };

  struct PartialMatch {
    const Rule& rule;
    TokenID newestToken;
    std::vector<TokenID> tokens;  // noToken for the inputs that are not matched yet
    std::vector<ValueID> values;  // anyValue for the variables that are not known yet
    size_t unmatchedInputsCount;
  };

  static constexpr TokenID noToken = -1;
  static constexpr int abortCheckPeriod = 256;

  const MatchOrdering ordering_;
  const TokensCompatibleFunc tokensCompatible_;

  std::vector<Rule> rules_;
  std::vector<PatternIndex> patterns_;

  // Addressed by token IDs. Null for the tokens that were removed or never added.
  std::vector<std::shared_ptr<const TokenPatternMatches>> tokens_;
  TokenID oldestToken_ = 0;

  std::set<Search> searches_;
  std::map<OrderingKey, Match> matches_;

  int candidatesUntilAbortCheck_ = abortCheckPeriod;

 public:
  Implementation(const std::vector<int>& patternVariableCounts,
                 const HypergraphMatcher::OrderingSpec& orderingSpec,
                 TokensCompatibleFunc tokensCompatible)
      : ordering_(orderingSpec), tokensCompatible_(std::move(tokensCompatible)) {
    for (const auto count : patternVariableCounts) {
      patterns_.push_back({{}, std::vector<VariableIndex>(count)});
    }
  }

  void addRule(const RuleID ruleID, const std::vector<RuleInput>& inputs) {
    size_t variablesCount = 0;
    for (const auto& input : inputs) {
      for (const auto variable : input.variables) {
        variablesCount = std::max(variablesCount, static_cast<size_t>(variable) + 1);
      }
    }
    rules_.push_back({ruleID, inputs, variablesCount});
    if (inputs.empty()) {
      const Match match{ruleID, {}};
      matches_.emplace(ordering_.key(match), match);
    }
    for (TokenID token = oldestToken_; token < static_cast<TokenID>(tokens_.size()); ++token) {
      addSearch(rules_.size() - 1, token);
    }
  }

  void addToken(const TokenID token, std::shared_ptr<const TokenPatternMatches> patternMatches) {
    tokens_.resize(token + 1);
    tokens_[token] = std::move(patternMatches);
    forEachCandidateList(token, [](CandidateList* list, const Candidate& candidate) {
      list->candidates.push_back(candidate);
      return false;
    });
    for (size_t ruleIndex = 0; ruleIndex < rules_.size(); ++ruleIndex) {
      addSearch(ruleIndex, token);
    }
  }

  void removeToken(const TokenID token) {
    if (!isPresent(token)) return;
    const auto patternMatches = std::exchange(tokens_[token], nullptr);
    forEachCandidateList(token, *patternMatches, [this](CandidateList* list, const Candidate&) {
      if (++list->removedCount * 2 > list->candidates.size()) {
        std::erase_if(list->candidates, [this](const Candidate& candidate) { return !isPresent(candidate.token); });
        list->removedCount = 0;
      }
      return list->candidates.empty();
    });
    while (oldestToken_ < static_cast<TokenID>(tokens_.size()) && !isPresent(oldestToken_)) ++oldestToken_;
  }

  std::optional<Match> nextMatch(const std::function<bool()>& abortRequested) {
    while (true) {
      while (!matches_.empty() && !areTokensPresent(matches_.begin()->second)) matches_.erase(matches_.begin());
      if (searches_.empty() || (!matches_.empty() && matches_.begin()->first < searches_.begin()->lowerBound)) break;

      const Search search = *searches_.begin();
      if (isPresent(search.newestToken)) {
        // Older tokens might have been removed since the search was added.
        auto lowerBound = searchLowerBound(search.ruleIndex, search.newestToken);
        if (search.lowerBound < lowerBound) {
          searches_.erase(searches_.begin());
          searches_.insert({std::move(lowerBound), search.newestToken, search.ruleIndex});
          continue;
        }
        findMatches(search, abortRequested);
      }
      // If the search was aborted, we don't get here, so it starts again next time.
      searches_.erase(searches_.begin());
    }
    if (matches_.empty()) return std::nullopt;
    return matches_.begin()->second;
  }

  void deleteMatch(const Match& match) { matches_.erase(ordering_.key(match)); }

 private:
  bool isPresent(const TokenID token) const {
    return token < static_cast<TokenID>(tokens_.size()) && tokens_[token] != nullptr;
  }

  bool areTokensPresent(const Match& match) const {
    return std::ranges::all_of(match.inputTokens, [this](const TokenID token) { return isPresent(token); });
  }

  void forEachCandidateList(const TokenID token, const auto& function) {
    forEachCandidateList(token, *tokens_[token], function);
  }

  /** @brief Calls the function for all lists that should have the token. The lists of values for which it returns true
   * are erased.
   */
  void forEachCandidateList(const TokenID token, const TokenPatternMatches& patternMatches, const auto& function) {
    for (size_t pattern = 0; pattern < patterns_.size(); ++pattern) {
      auto& index = patterns_[pattern];
      for (size_t way = 0; way < patternMatches[pattern].size(); ++way) {
        const Candidate candidate{token, way};
        function(&index.allCandidates, candidate);
        for (size_t variable = 0; variable < index.variables.size(); ++variable) {
          auto& [candidatesByValue, anyValueCandidates] = index.variables[variable];
          const auto value = patternMatches[pattern][way][variable];
          if (value == anyValue) {
            function(&anyValueCandidates, candidate);
          } else if (function(&candidatesByValue[value], candidate)) {
            candidatesByValue.erase(value);
          }
        }
      }
    }
  }

  void addSearch(const size_t ruleIndex, const TokenID token) {
    if (!isPresent(token)) return;
    const bool matchesAnyInput = std::ranges::any_of(rules_[ruleIndex].inputs, [this, token](const RuleInput& input) {
      return !(*tokens_[token])[input.pattern].empty();
    });
    if (matchesAnyInput) searches_.insert({searchLowerBound(ruleIndex, token), token, ruleIndex});
  }

  OrderingKey searchLowerBound(const size_t ruleIndex, const TokenID token) const {
    const auto& rule = rules_[ruleIndex];
    return ordering_.lowerBound(rule.id, rule.inputs.size(), oldestToken_, token);
  }

  void findMatches(const Search& search, const std::function<bool()>& abortRequested) {
    const auto& rule = rules_[search.ruleIndex];
    PartialMatch match{rule,
                       search.newestToken,
                       std::vector<TokenID>(rule.inputs.size(), noToken),
                       std::vector<ValueID>(rule.variablesCount, anyValue),
                       rule.inputs.size()};
    for (size_t input = 0; input < rule.inputs.size(); ++input) {
      const auto waysCount = (*tokens_[search.newestToken])[rule.inputs[input].pattern].size();
      for (size_t way = 0; way < waysCount; ++way) {
        matchInput(&match, input, {search.newestToken, way}, abortRequested);
      }
    }
  }

  /** @brief Matches the input to the candidate if possible, finds all matches with it, and reverts the partial match.
   */
  void matchInput(PartialMatch* match,
                  const size_t input,
                  const Candidate& candidate,
                  const std::function<bool()>& abortRequested) {
    if (--candidatesUntilAbortCheck_ == 0) {
      candidatesUntilAbortCheck_ = abortCheckPeriod;
      if (abortRequested()) throw Error::Aborted;
    }

    const auto& [token, way] = candidate;
    if (!isPresent(token) || std::ranges::find(match->tokens, token) != match->tokens.end()) return;

    const auto& [pattern, variables] = match->rule.inputs[input];
    const auto& candidateValues = (*tokens_[token])[pattern][way];
    std::vector<int> newVariables;
    bool isMatching = true;
    for (size_t i = 0; isMatching && i < variables.size(); ++i) {
      if (candidateValues[i] == anyValue) continue;
      auto& value = match->values[variables[i]];
      if (value == anyValue) {
        value = candidateValues[i];
        newVariables.push_back(variables[i]);
      } else {
        isMatching = value == candidateValues[i];
      }
    }

    if (isMatching && isCompatible(*match, token)) {
      match->tokens[input] = token;
      --match->unmatchedInputsCount;
      if (match->unmatchedInputsCount == 0) {
        const Match completeMatch{match->rule.id, match->tokens};
        matches_.emplace(ordering_.key(completeMatch), completeMatch);
      } else {
        matchRemainingInputs(match, abortRequested);
      }
      ++match->unmatchedInputsCount;
      match->tokens[input] = noToken;
    }

    for (const auto variable : newVariables) match->values[variable] = anyValue;
  }

  bool isCompatible(const PartialMatch& match, const TokenID token) const {
    return !tokensCompatible_ || std::ranges::all_of(match.tokens, [this, token](const TokenID otherToken) {
      return otherToken == noToken || tokensCompatible_(otherToken, token);
    });
  }

  void matchRemainingInputs(PartialMatch* match, const std::function<bool()>& abortRequested) {
    const auto [input, candidateLists] = inputWithFewestCandidates(*match);
    for (const auto* list : candidateLists) {
      if (list == nullptr) continue;
      for (const auto& candidate : list->candidates) {
        if (candidate.token >= match->newestToken) break;
        matchInput(match, input, candidate, abortRequested);
      }
    }
  }

  /** @brief Selects the unmatched input that needs the least branching, and yields the lists with all its candidates.
   */
  std::pair<size_t, std::array<const CandidateList*, 2>> inputWithFewestCandidates(const PartialMatch& match) const {
    std::pair<size_t, std::array<const CandidateList*, 2>> result;
    size_t fewestCandidates = std::numeric_limits<size_t>::max();
    const auto updateResult = [&](const size_t input, const CandidateList* first, const CandidateList* second) {
      const auto count = (first ? first->candidates.size() : 0) + (second ? second->candidates.size() : 0);
      if (count < fewestCandidates) {
        fewestCandidates = count;
        result = {input, {first, second}};
      }
    };

    for (size_t input = 0; input < match.rule.inputs.size(); ++input) {
      if (match.tokens[input] != noToken) continue;
      const auto& [pattern, variables] = match.rule.inputs[input];
      const auto& index = patterns_[pattern];
      updateResult(input, &index.allCandidates, nullptr);
      for (size_t i = 0; i < variables.size(); ++i) {
        const auto value = match.values[variables[i]];
        if (value == anyValue) continue;
        const auto& [candidatesByValue, anyValueCandidates] = index.variables[i];
        const auto iterator = candidatesByValue.find(value);
        updateResult(input, iterator == candidatesByValue.end() ? nullptr : &iterator->second, &anyValueCandidates);
      }
    }
    return result;
  }
};

TokenMatcher::TokenMatcher(const std::vector<int>& patternVariableCounts,
                           const HypergraphMatcher::OrderingSpec& orderingSpec,
                           TokensCompatibleFunc tokensCompatible)
    : implementation_(
          std::make_shared<Implementation>(patternVariableCounts, orderingSpec, std::move(tokensCompatible))) {}

void TokenMatcher::addRule(const RuleID ruleID, const std::vector<RuleInput>& inputs) {
  implementation_->addRule(ruleID, inputs);
}

void TokenMatcher::addToken(const TokenID token, std::shared_ptr<const TokenPatternMatches> patternMatches) {
  implementation_->addToken(token, std::move(patternMatches));
}

void TokenMatcher::removeToken(const TokenID token) { implementation_->removeToken(token); }

std::optional<Match> TokenMatcher::nextMatch(const std::function<bool()>& abortRequested) {
  return implementation_->nextMatch(abortRequested);
}

void TokenMatcher::deleteMatch(const Match& match) { implementation_->deleteMatch(match); }
}  // namespace SetReplace
