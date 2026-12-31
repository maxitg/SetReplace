#include "TokenMatcher.hpp"

#include <algorithm>
#include <array>
#include <compare>
#include <functional>
#include <iterator>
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
    const auto any =
        std::ranges::find(orderingSpec_, OrderingFunction::Any, [](const auto& ordering) { return ordering.first; });
    if (any != orderingSpec_.end()) {
      // This order needs the fewest searches, as matches of a token go before the ones of all newer tokens.
      orderingSpec_.erase(any, orderingSpec_.end());
      orderingSpec_.emplace_back(OrderingFunction::ReverseSortedInputTokenIndices, OrderingDirection::Normal);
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
      } else {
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

  /** @brief Whether lowerBound is the smallest for the newest newestToken rather than for the oldest one.
   */
  bool newestTokensFirst() const {
    for (const auto& [function, direction] : orderingSpec_) {
      if (function == OrderingFunction::SortedInputTokenIndices ||
          function == OrderingFunction::ReverseSortedInputTokenIndices) {
        return direction == OrderingDirection::Reverse;
      } else if (function == OrderingFunction::InputTokenIndices) {
        return false;  // the bound does not depend on newestToken
      }
    }
    return false;
  }

  /** @brief Beginning of a key that is not larger than the key of any match of the rule to newestToken and older
   * tokens.
   * @details It either never decreases or never increases with newestToken, see newestTokensFirst.
   * @param olderTokensBounds function that yields sorted lower bounds for all tokens except the newest one.
   */
  OrderingKey lowerBound(const RuleID rule,
                         const size_t inputsCount,
                         const TokenID newestToken,
                         const auto& olderTokensBounds) const {
    OrderingKey result;
    const auto olderTokensCount = inputsCount - 1;
    for (const auto& [function, direction] : orderingSpec_) {
      if (function == OrderingFunction::RuleIndex) {
        append({rule}, direction, &result);
        continue;
      } else if (function == OrderingFunction::ReverseSortedInputTokenIndices) {
        append({newestToken}, direction, &result);
      } else if (function == OrderingFunction::SortedInputTokenIndices) {
        std::vector<int64_t> tokens;
        if (direction == OrderingDirection::Normal) {
          tokens = olderTokensBounds();
          tokens.push_back(newestToken);
        } else {
          tokens.push_back(newestToken - static_cast<TokenID>(olderTokensCount));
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
    std::set<PatternID> patterns;  // patterns of all inputs
    size_t variablesCount;
    std::set<TokenID> unsearchedTokens;  // tokens for which we haven't searched for matches with older tokens
  };

  /** @brief A token and one of the ways it matches a pattern.
   */
  struct Candidate {
    TokenID token;
    size_t way;

    std::strong_ordering operator<=>(const Candidate&) const = default;
  };

  /** @brief Older tokens go first, so that searches can stop at the newest token they need.
   */
  using Candidates = std::set<Candidate>;

  /** @brief Candidates by the value of a variable.
   * @details Variables that no rule shares between its inputs are never known before their input is matched. They are
   * not indexed, because the index takes a lot of memory.
   */
  struct VariableIndex {
    bool isIndexed = false;
    std::unordered_map<ValueID, Candidates> candidatesByValue;
    Candidates anyValueCandidates;
  };

  struct PatternIndex {
    Candidates allCandidates;
    std::vector<VariableIndex> variables;
  };

  enum class IndexChange { Insert, Erase };

  /** @brief A search for all matches of a rule to a token and tokens older than it.
   */
  struct Search {
    OrderingKey lowerBound;
    TokenID newestToken;
    Rule* rule;
  };

  struct PartialMatch {
    const Rule& rule;
    TokenID newestToken;
    std::vector<TokenID> tokens;      // noToken for the inputs that are not matched yet
    std::vector<ValueID> values;      // anyValue for the variables that are not known yet
    std::vector<int> knownVariables;  // in the order in which their values became known
    size_t unmatchedInputsCount;
  };

  static constexpr TokenID noToken = -1;
  static constexpr int abortCheckPeriod = 256;

  const MatchOrdering ordering_;
  const bool newestTokensFirst_;
  const TokensCompatibleFunc tokensCompatible_;

  std::vector<Rule> rules_;
  std::vector<PatternIndex> patterns_;

  // Addressed by token IDs. Null for the tokens that were removed or never added.
  std::vector<std::shared_ptr<const TokenPatternMatches>> tokens_;

  // Matches of removed tokens are only deleted once there can be more of them than of the other ones.
  std::map<OrderingKey, Match> matches_;
  std::vector<size_t> matchCounts_;         // numbers of matches with each of the tokens that are not removed
  size_t removedTokensInMatchesCount_ = 0;  // removed tokens are counted separately in each match

  int stepsUntilAbortCheck_ = abortCheckPeriod;

 public:
  Implementation(const std::vector<size_t>& patternVariableCounts,
                 const HypergraphMatcher::OrderingSpec& orderingSpec,
                 TokensCompatibleFunc tokensCompatible)
      : ordering_(orderingSpec),
        newestTokensFirst_(ordering_.newestTokensFirst()),
        tokensCompatible_(std::move(tokensCompatible)) {
    for (const auto count : patternVariableCounts) {
      patterns_.push_back({{}, std::vector<VariableIndex>(count)});
    }
  }

  void addRule(const RuleID ruleID, const std::vector<RuleInput>& inputs) {
    std::set<PatternID> patterns;
    size_t variablesCount = 0;
    for (const auto& [pattern, variables] : inputs) {
      if (pattern < 0 || pattern >= static_cast<PatternID>(patterns_.size()) ||
          variables.size() != patterns_[pattern].variables.size()) {
        throw Error::InvalidRule;
      }
      patterns.insert(pattern);
      for (const auto variable : variables) {
        if (variable < 0) throw Error::InvalidRule;
        variablesCount = std::max(variablesCount, static_cast<size_t>(variable) + 1);
      }
    }
    indexSharedVariables(inputs, variablesCount);
    auto& rule = rules_.emplace_back(Rule{ruleID, inputs, patterns, variablesCount, {}});
    if (inputs.empty()) {
      insertMatch({ruleID, {}});
      return;
    }
    for (const auto pattern : patterns) {
      for (const auto& candidate : patterns_[pattern].allCandidates) rule.unsearchedTokens.insert(candidate.token);
    }
  }

  void addToken(const TokenID token, std::shared_ptr<const TokenPatternMatches> patternMatches) {
    if (token < static_cast<TokenID>(tokens_.size()) || token >= static_cast<TokenID>(tokens_.max_size()) ||
        !isValid(patternMatches)) {
      throw Error::InvalidToken;
    }
    matchCounts_.resize(token + 1);
    tokens_.resize(token + 1);
    tokens_[token] = std::move(patternMatches);
    changeIndices(IndexChange::Insert, token, *tokens_[token]);
    for (auto& rule : rules_) {
      const bool matchesAnyInput = std::ranges::any_of(
          rule.patterns, [&](const PatternID pattern) { return !(*tokens_[token])[pattern].empty(); });
      if (matchesAnyInput) rule.unsearchedTokens.insert(token);
    }
  }

  bool isValid(const std::shared_ptr<const TokenPatternMatches>& patternMatches) const {
    return patternMatches &&
           std::ranges::equal(*patternMatches, patterns_, [](const auto& ways, const PatternIndex& pattern) {
             return std::ranges::all_of(ways,
                                        [&](const auto& values) { return values.size() == pattern.variables.size(); });
           });
  }

  void removeToken(const TokenID token) {
    if (!isPresent(token)) return;
    const auto patternMatches = std::exchange(tokens_[token], nullptr);
    changeIndices(IndexChange::Erase, token, *patternMatches);
    for (auto& rule : rules_) rule.unsearchedTokens.erase(token);
    removedTokensInMatchesCount_ += std::exchange(matchCounts_[token], 0);
  }

  std::optional<Match> nextMatch(const std::function<bool()>& abortRequested) {
    // If any of this is aborted, it continues next time.
    while (true) {
      if (removedTokensInMatchesCount_ * 2 > matches_.size()) deleteMatchesOfRemovedTokens(abortRequested);
      while (!matches_.empty() && !areTokensPresent(matches_.begin()->second)) {
        checkAbort(abortRequested);
        eraseMatch(matches_.begin());
      }
      const auto search = nextSearch();
      if (!search || (!matches_.empty() && matches_.begin()->first < search->lowerBound)) break;
      findMatches(*search, abortRequested);
      search->rule->unsearchedTokens.erase(search->newestToken);
    }
    if (matches_.empty()) return std::nullopt;
    return matches_.begin()->second;
  }

  void deleteMatch(const Match& match) {
    const auto iterator = matches_.find(ordering_.key(match));
    if (iterator != matches_.end()) eraseMatch(iterator);
  }

 private:
  bool isPresent(const TokenID token) const {
    return token >= 0 && token < static_cast<TokenID>(tokens_.size()) && tokens_[token] != nullptr;
  }

  bool areTokensPresent(const Match& match) const {
    return std::ranges::all_of(match.inputTokens, [this](const TokenID token) { return isPresent(token); });
  }

  void checkAbort(const std::function<bool()>& abortRequested) {
    if (--stepsUntilAbortCheck_ > 0) return;
    stepsUntilAbortCheck_ = abortCheckPeriod;
    if (abortRequested()) throw Error::Aborted;
  }

  /** @brief Indexes the variables that are in more than one of the inputs, including the tokens that already exist.
   */
  void indexSharedVariables(const std::vector<RuleInput>& inputs, const size_t variablesCount) {
    std::vector<std::set<size_t>> inputsByVariable(variablesCount);
    for (size_t input = 0; input < inputs.size(); ++input) {
      for (const auto variable : inputs[input].variables) inputsByVariable[variable].insert(input);
    }
    for (const auto& [pattern, variables] : inputs) {
      auto& index = patterns_[pattern];
      for (size_t i = 0; i < variables.size(); ++i) {
        if (index.variables[i].isIndexed || inputsByVariable[variables[i]].size() < 2) continue;
        index.variables[i].isIndexed = true;
        for (const auto& candidate : index.allCandidates) {
          const auto value = (*tokens_[candidate.token])[pattern][candidate.way][i];
          changeIndex(IndexChange::Insert, candidate, value, &index.variables[i]);
        }
      }
    }
  }

  static void changeCandidates(const IndexChange change, const Candidate& candidate, Candidates* candidates) {
    if (change == IndexChange::Insert) {
      candidates->insert(candidates->end(), candidate);
    } else {
      candidates->erase(candidate);
    }
  }

  static void changeIndex(const IndexChange change,
                          const Candidate& candidate,
                          const ValueID value,
                          VariableIndex* index) {
    if (!index->isIndexed) return;
    if (value == anyValue) return changeCandidates(change, candidate, &index->anyValueCandidates);
    const auto iterator = index->candidatesByValue.try_emplace(value).first;
    changeCandidates(change, candidate, &iterator->second);
    if (iterator->second.empty()) index->candidatesByValue.erase(iterator);
  }

  void changeIndices(const IndexChange change, const TokenID token, const TokenPatternMatches& patternMatches) {
    for (size_t pattern = 0; pattern < patterns_.size(); ++pattern) {
      auto& index = patterns_[pattern];
      for (size_t way = 0; way < patternMatches[pattern].size(); ++way) {
        const Candidate candidate{token, way};
        changeCandidates(change, candidate, &index.allCandidates);
        for (size_t variable = 0; variable < index.variables.size(); ++variable) {
          changeIndex(change, candidate, patternMatches[pattern][way][variable], &index.variables[variable]);
        }
      }
    }
  }

  /** @brief Selects the search that can have the first match out of the ones not found yet.
   * @details Bounds change if old tokens are removed, so they are only computed for the first search of each rule.
   */
  std::optional<Search> nextSearch() {
    std::optional<Search> result;
    for (auto& rule : rules_) {
      if (rule.unsearchedTokens.empty()) continue;
      const auto token = newestTokensFirst_ ? *rule.unsearchedTokens.rbegin() : *rule.unsearchedTokens.begin();
      auto lowerBound =
          ordering_.lowerBound(rule.id, rule.inputs.size(), token, [this, &rule]() { return olderTokensBounds(rule); });
      if (!result || lowerBound < result->lowerBound) result = {std::move(lowerBound), token, &rule};
    }
    return result;
  }

  /** @brief Lower bounds for the sorted tokens of any match, except for its newest token.
   */
  std::vector<TokenID> olderTokensBounds(const Rule& rule) const {
    const auto maxCount = rule.inputs.size() - 1;

    // The tokens are different, so they can't be older than the same number of the oldest tokens that match any input.
    std::set<TokenID> oldestTokens;
    for (const auto pattern : rule.patterns) {
      const auto& candidates = patterns_[pattern].allCandidates;
      auto candidate = candidates.begin();
      for (size_t i = 0; i < maxCount && candidate != candidates.end(); ++i) {
        oldestTokens.insert(candidate->token);
        candidate = candidates.lower_bound({candidate->token + 1, 0});
      }
    }
    std::vector<TokenID> result(oldestTokens.begin(), oldestTokens.end());
    if (result.size() > maxCount) result.resize(maxCount);

    // Each input has a different token, which can't be older than the oldest token that matches this input.
    std::vector<TokenID> oldestTokensByInput;
    for (const auto& input : rule.inputs) {
      const auto& candidates = patterns_[input.pattern].allCandidates;
      if (!candidates.empty()) oldestTokensByInput.push_back(candidates.begin()->token);
    }
    std::ranges::sort(oldestTokensByInput);
    for (size_t i = 0; i < std::min(result.size(), oldestTokensByInput.size()); ++i) {
      result[i] = std::max(result[i], oldestTokensByInput[i]);
    }
    return result;
  }

  void insertMatch(const Match& match) {
    if (!matches_.emplace(ordering_.key(match), match).second) return;
    for (const auto token : match.inputTokens) ++matchCounts_[token];
  }

  std::map<OrderingKey, Match>::iterator eraseMatch(const std::map<OrderingKey, Match>::iterator iterator) {
    for (const auto token : iterator->second.inputTokens) {
      --(isPresent(token) ? matchCounts_[token] : removedTokensInMatchesCount_);
    }
    return matches_.erase(iterator);
  }

  void deleteMatchesOfRemovedTokens(const std::function<bool()>& abortRequested) {
    for (auto iterator = matches_.begin(); iterator != matches_.end();) {
      checkAbort(abortRequested);
      iterator = areTokensPresent(iterator->second) ? std::next(iterator) : eraseMatch(iterator);
    }
  }

  void findMatches(const Search& search, const std::function<bool()>& abortRequested) {
    const auto& rule = *search.rule;
    PartialMatch match{rule,
                       search.newestToken,
                       std::vector<TokenID>(rule.inputs.size(), noToken),
                       std::vector<ValueID>(rule.variablesCount, anyValue),
                       {},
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
    checkAbort(abortRequested);

    const auto& [token, way] = candidate;
    if (std::ranges::find(match->tokens, token) != match->tokens.end()) return;

    const auto& [pattern, variables] = match->rule.inputs[input];
    const auto& candidateValues = (*tokens_[token])[pattern][way];
    const auto previousKnownVariablesCount = match->knownVariables.size();
    bool isMatching = true;
    for (size_t i = 0; isMatching && i < variables.size(); ++i) {
      if (candidateValues[i] == anyValue) continue;
      auto& value = match->values[variables[i]];
      if (value == anyValue) {
        value = candidateValues[i];
        match->knownVariables.push_back(variables[i]);
      } else {
        isMatching = value == candidateValues[i];
      }
    }

    if (isMatching && isCompatible(*match, token)) {
      match->tokens[input] = token;
      --match->unmatchedInputsCount;
      if (match->unmatchedInputsCount == 0) {
        insertMatch({match->rule.id, match->tokens});
      } else {
        matchRemainingInputs(match, abortRequested);
      }
      ++match->unmatchedInputsCount;
      match->tokens[input] = noToken;
    }

    while (match->knownVariables.size() > previousKnownVariablesCount) {
      match->values[match->knownVariables.back()] = anyValue;
      match->knownVariables.pop_back();
    }
  }

  bool isCompatible(const PartialMatch& match, const TokenID token) const {
    return !tokensCompatible_ || std::ranges::all_of(match.tokens, [this, token](const TokenID otherToken) {
      return otherToken == noToken || tokensCompatible_(otherToken, token);
    });
  }

  void matchRemainingInputs(PartialMatch* match, const std::function<bool()>& abortRequested) {
    const auto [input, candidateSets] = inputWithFewestCandidates(*match);
    for (const auto* candidates : candidateSets) {
      if (candidates == nullptr) continue;
      for (const auto& candidate : *candidates) {
        if (candidate.token >= match->newestToken) break;
        matchInput(match, input, candidate, abortRequested);
      }
    }
  }

  /** @brief Selects the unmatched input that needs the least branching, and yields the sets with all its candidates.
   */
  std::pair<size_t, std::array<const Candidates*, 2>> inputWithFewestCandidates(const PartialMatch& match) const {
    // Sizes of the sets include tokens that are too new, so we have to count the candidates. We only count as many of
    // them as needed to compare the inputs, which takes about as much time as matching the ones of the selected input.
    for (size_t maxCount = 16;; maxCount *= 2) {
      std::pair<size_t, std::array<const Candidates*, 2>> result;
      size_t fewestCandidates = maxCount;
      const auto updateResult = [&](const size_t input, const Candidates* first, const Candidates* second) {
        size_t count = 0;
        for (const auto* candidates : {first, second}) {
          if (candidates == nullptr) continue;
          for (const auto& candidate : *candidates) {
            if (candidate.token >= match.newestToken) break;
            if (++count == fewestCandidates) return;
          }
        }
        fewestCandidates = count;
        result = {input, {first, second}};
      };

      for (const bool hasKnownVariables :
           {true, false}) {  // the ones with known variables usually have fewer candidates
        for (size_t input = 0; fewestCandidates > 0 && input < match.rule.inputs.size(); ++input) {
          if (match.tokens[input] != noToken) continue;
          const auto& [pattern, variables] = match.rule.inputs[input];
          const auto& index = patterns_[pattern];
          if (!hasKnownVariables) updateResult(input, &index.allCandidates, nullptr);
          for (size_t i = 0; hasKnownVariables && i < variables.size(); ++i) {
            const auto value = match.values[variables[i]];
            if (value == anyValue) continue;
            const auto& [isIndexed, candidatesByValue, anyValueCandidates] = index.variables[i];
            if (!isIndexed) continue;
            const auto iterator = candidatesByValue.find(value);
            updateResult(input, iterator == candidatesByValue.end() ? nullptr : &iterator->second, &anyValueCandidates);
          }
        }
      }
      if (fewestCandidates < maxCount) return result;
    }
  }
};

TokenMatcher::TokenMatcher(const std::vector<size_t>& patternVariableCounts,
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

bool TokenMatcher::isValid(const std::shared_ptr<const TokenPatternMatches>& patternMatches) const {
  return implementation_->isValid(patternMatches);
}

void TokenMatcher::removeToken(const TokenID token) { implementation_->removeToken(token); }

std::optional<Match> TokenMatcher::nextMatch(const std::function<bool()>& abortRequested) {
  return implementation_->nextMatch(abortRequested);
}

void TokenMatcher::deleteMatch(const Match& match) { implementation_->deleteMatch(match); }
}  // namespace SetReplace
