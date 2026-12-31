#include "SetSubstitutionSystem.hpp"

#include <algorithm>
#include <functional>
#include <memory>
#include <optional>
#include <vector>

namespace SetReplace {
class SetSubstitutionSystem::Implementation {
 private:
  const EventSelection eventSelection_;
  TokenEventGraph graph_;
  TokenMatcher matcher_;

 public:
  Implementation(const std::vector<size_t>& patternVariableCounts,
                 const std::vector<std::vector<TokenMatcher::RuleInput>>& rules,
                 const std::vector<PatternMatchesPtr>& initialTokens,
                 const EventSelection& eventSelection,
                 const HypergraphMatcher::OrderingSpec& orderingSpec)
      : eventSelection_(eventSelection),
        graph_(static_cast<int>(initialTokens.size()), separationTrackingMethod()),
        matcher_(patternVariableCounts, orderingSpec, tokensCompatibleFunc()) {
    for (size_t rule = 0; rule < rules.size(); ++rule) {
      matcher_.addRule(static_cast<RuleID>(rule), rules[rule]);
    }
    if (!areValid(initialTokens)) throw TokenMatcher::Error::InvalidToken;
    addTokensToMatcher(graph_.allTokenIDs(), initialTokens);
  }

  // The members refer to each other.
  Implementation(const Implementation&) = delete;
  Implementation& operator=(const Implementation&) = delete;

  std::optional<Match> nextMatch(const std::function<bool()>& abortRequested) {
    return matcher_.nextMatch(abortRequested);
  }

  bool canOutputsBeInputs(const Match& match) const {
    return eventSelection_.maxDestroyerEvents > 0 &&
           (match.inputTokens.empty() ? 0 < eventSelection_.maxGeneration
                                      : std::ranges::all_of(match.inputTokens, [this](const TokenID token) {
                                          return graph_.tokenGeneration(token) + 1 < eventSelection_.maxGeneration;
                                        }));
  }

  void addEvent(const Match& match, const std::vector<PatternMatchesPtr>& outputs) {
    if (!std::ranges::all_of(match.inputTokens,
                             [this](const TokenID token) { return canHaveMoreDestroyerEvents(token); })) {
      throw Error::InvalidMatch;
    }
    if (canOutputsBeInputs(match) && !areValid(outputs)) throw TokenMatcher::Error::InvalidToken;

    const auto outputTokens = graph_.addEvent(match.rule, match.inputTokens, static_cast<int>(outputs.size()));
    for (const auto token : match.inputTokens) {
      if (!canHaveMoreDestroyerEvents(token)) matcher_.removeToken(token);
    }
    addTokensToMatcher(outputTokens, outputs);
  }

  void deleteMatch(const Match& match) { matcher_.deleteMatch(match); }

  const TokenEventGraph& tokenEventGraph() const { return graph_; }

 private:
  // Tokens always exist at the same time if there is only one history.
  bool needsSeparation() const { return eventSelection_.onlySpacelike && eventSelection_.maxDestroyerEvents > 1; }

  TokenEventGraph::SeparationTrackingMethod separationTrackingMethod() const {
    return needsSeparation() ? TokenEventGraph::SeparationTrackingMethod::DestroyerChoices
                             : TokenEventGraph::SeparationTrackingMethod::None;
  }

  TokenMatcher::TokensCompatibleFunc tokensCompatibleFunc() const {
    if (!needsSeparation()) return nullptr;
    return [this](const TokenID first, const TokenID second) {
      return graph_.tokenSeparation(first, second) == SeparationType::Spacelike;
    };
  }

  bool areValid(const std::vector<PatternMatchesPtr>& tokens) const {
    return std::ranges::all_of(tokens, [this](const auto& token) { return matcher_.isValid(token); });
  }

  bool canHaveMoreDestroyerEvents(const TokenID token) const {
    return static_cast<int64_t>(graph_.destroyerEventsCount(token)) < eventSelection_.maxDestroyerEvents;
  }

  void addTokensToMatcher(const std::vector<TokenID>& tokens, const std::vector<PatternMatchesPtr>& patternMatches) {
    for (size_t i = 0; i < tokens.size(); ++i) {
      if (canHaveMoreDestroyerEvents(tokens[i]) && graph_.tokenGeneration(tokens[i]) < eventSelection_.maxGeneration) {
        matcher_.addToken(tokens[i], patternMatches[i]);
      }
    }
  }
};

SetSubstitutionSystem::SetSubstitutionSystem(const std::vector<size_t>& patternVariableCounts,
                                             const std::vector<std::vector<TokenMatcher::RuleInput>>& rules,
                                             const std::vector<PatternMatchesPtr>& initialTokens,
                                             const EventSelection& eventSelection,
                                             const HypergraphMatcher::OrderingSpec& orderingSpec)
    : implementation_(std::make_shared<Implementation>(
          patternVariableCounts, rules, initialTokens, eventSelection, orderingSpec)) {}

std::optional<Match> SetSubstitutionSystem::nextMatch(const std::function<bool()>& abortRequested) {
  return implementation_->nextMatch(abortRequested);
}

bool SetSubstitutionSystem::canOutputsBeInputs(const Match& match) const {
  return implementation_->canOutputsBeInputs(match);
}

void SetSubstitutionSystem::addEvent(const Match& match, const std::vector<PatternMatchesPtr>& outputs) {
  implementation_->addEvent(match, outputs);
}

void SetSubstitutionSystem::deleteMatch(const Match& match) { implementation_->deleteMatch(match); }

const TokenEventGraph& SetSubstitutionSystem::tokenEventGraph() const { return implementation_->tokenEventGraph(); }
}  // namespace SetReplace
