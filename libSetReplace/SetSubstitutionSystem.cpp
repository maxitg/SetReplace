#include "SetSubstitutionSystem.hpp"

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
    addTokensToMatcher(graph_.allTokenIDs(), initialTokens);
  }

  // The members refer to each other.
  Implementation(const Implementation&) = delete;
  Implementation& operator=(const Implementation&) = delete;

  std::optional<Match> nextMatch(const std::function<bool()>& abortRequested) {
    return matcher_.nextMatch(abortRequested);
  }

  void addEvent(const Match& match, const std::vector<PatternMatchesPtr>& outputs) {
    const auto outputTokens = graph_.addEvent(match.rule, match.inputTokens, static_cast<int>(outputs.size()));
    matcher_.deleteMatch(match);
    for (const auto token : match.inputTokens) {
      if (!canHaveMoreDestroyerEvents(token)) matcher_.removeToken(token);
    }
    addTokensToMatcher(outputTokens, outputs);
  }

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

void SetSubstitutionSystem::addEvent(const Match& match, const std::vector<PatternMatchesPtr>& outputs) {
  implementation_->addEvent(match, outputs);
}

const TokenEventGraph& SetSubstitutionSystem::tokenEventGraph() const { return implementation_->tokenEventGraph(); }
}  // namespace SetReplace
