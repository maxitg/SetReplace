#include "TokenEventGraph.hpp"

#include <algorithm>
#include <limits>
#include <memory>
#include <shared_mutex>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace SetReplace {
class TokenEventGraph::Implementation {
  // the first event is the "fake" initialization event
  std::vector<Event> events_;
  std::vector<EventID> tokenIDsToCreatorEvents_;
  std::vector<uint64_t> tokenIDsToDestroyerEventsCount_;

  // needed to return the largest generation in O(1)
  Generation largestGeneration_ = 0;

  SeparationTrackingMethod separationTrackingMethod_;

  // Allows one to determine the type of separation between tokens.
  // Addressed as destroyerChoices[eventID][tokenID] -> eventID.
  // For each event E, tells one which events need to be chosen as destroyers for each of the tokens in order to make E
  // possible. If there is no value for a given token, it means any destroyer can be chosen.
  std::vector<std::unordered_map<TokenID, EventID>> destroyerChoices_;

  // If false, destroyerChoices is meaningless, and not computed.
  bool isSpacelikeEvolution_ = true;

  // All creators of the tokens that have several, the first one first. A token only gets another creator while it is
  // not an input of any event, so the creators of the tokens in destroyerChoices_ never change.
  std::unordered_map<TokenID, std::vector<EventID>> alternativeCreators_;

  // Whether destroyerChoices_ of the event has tokens with several creators. The choices that their creators require
  // are not in destroyerChoices_ of the event, because they depend on which creator is chosen.
  std::vector<bool> hasAlternativeHistories_;

  // A history that is being searched for: the destroyers chosen so far, the tokens that should exist after it, the
  // creators chosen for the tokens with several, and all such tokens that need a creator (with and without one).
  // The destroyers and the creators are also listed in the order they were chosen, to undo choices.
  struct PartialHistory {
    std::unordered_map<TokenID, EventID> destroyers;
    std::unordered_set<TokenID> existingTokens;
    std::unordered_map<TokenID, EventID> creators;
    std::vector<TokenID> tokensNeedingCreators;
    std::vector<TokenID> destroyedTokens;
    std::vector<TokenID> tokensWithCreators;
  };

  struct TokenPairHash {
    size_t operator()(const std::pair<TokenID, TokenID>& tokens) const {
      return std::hash<TokenID>()(tokens.first) * 0x9e3779b97f4a7c15 + std::hash<TokenID>()(tokens.second);
    }
  };

  // Whether two tokens can exist together, for pairs with tokens that do not have a unique history, which need a
  // search. The value is -1 if they can, which stays true, and otherwise the sum of the numbers of creators the two
  // tokens had when they could not: a token gets new histories only with a new creator.
  mutable std::unordered_map<std::pair<TokenID, TokenID>, int64_t, TokenPairHash> tokensExistTogetherCache_;

  // The matcher asks for separations from several threads.
  mutable std::shared_mutex tokensExistTogetherCacheMutex_;

 public:
  explicit Implementation(const int initialTokenCount, const SeparationTrackingMethod separationTrackingMethod)
      : separationTrackingMethod_(separationTrackingMethod) {
    addEvent(initialConditionRule, {}, initialTokenCount);
  }

  std::vector<TokenID> addEvent(const RuleID ruleID,
                                const std::vector<TokenID>& initialTokens,
                                const int outputTokenCount) {
    incrementDestroyerEventsCount(initialTokens);
    const auto newTokens = createTokens(events_.size(), outputTokenCount);
    const Generation generation = newEventGeneration(initialTokens);
    events_.push_back({ruleID, initialTokens, newTokens, generation});
    largestGeneration_ = std::max(largestGeneration_, generation);
    if (separationTrackingMethod_ == SeparationTrackingMethod::DestroyerChoices) addLastEventDestroyerChoices();
    return newTokens;
  }

  void addEventWithExistingOutputs(const RuleID ruleID,
                                   const std::vector<TokenID>& inputTokens,
                                   const std::vector<TokenID>& outputTokens) {
    incrementDestroyerEventsCount(inputTokens);
    const Generation generation = newEventGeneration(inputTokens);
    events_.push_back({ruleID, inputTokens, outputTokens, generation});
    largestGeneration_ = std::max(largestGeneration_, generation);
    // No token is created by this event, so its choices are never used. They are only added because destroyerChoices_
    // is addressed by event IDs.
    if (separationTrackingMethod_ == SeparationTrackingMethod::DestroyerChoices && isSpacelikeEvolution_) {
      destroyerChoices_.emplace_back();
      hasAlternativeHistories_.push_back(false);
    }
  }

  std::vector<TokenID> addEventWithAlternativeOutputs(const RuleID ruleID,
                                                      const std::vector<TokenID>& inputTokens,
                                                      const std::vector<TokenID>& outputTokens) {
    incrementDestroyerEventsCount(inputTokens);
    const EventID eventID = static_cast<EventID>(events_.size());
    std::vector<TokenID> allOutputTokens = outputTokens;
    for (auto& token : allOutputTokens) {
      if (token < 0) {
        token = createTokens(eventID, 1).front();
      } else {
        auto& creators = alternativeCreators_[token];
        if (creators.empty()) creators.push_back(tokenIDsToCreatorEvents_[token]);
        creators.push_back(eventID);
      }
    }
    const Generation generation = newEventGeneration(inputTokens);
    events_.push_back({ruleID, inputTokens, allOutputTokens, generation});
    largestGeneration_ = std::max(largestGeneration_, generation);
    if (separationTrackingMethod_ == SeparationTrackingMethod::DestroyerChoices) addLastEventDestroyerChoices();
    return allOutputTokens;
  }

  bool hasUniqueHistory(const std::vector<TokenID>& tokens) const {
    return std::all_of(tokens.begin(), tokens.end(), [this](const TokenID& token) { return hasUniqueHistory(token); });
  }

  bool canHappenTogether(const std::vector<EventID>& events, const std::vector<TokenID>& tokens) const {
    if (!isSpacelikeEvolution_ || separationTrackingMethod_ == SeparationTrackingMethod::None) return false;
    PartialHistory history;
    for (const auto& token : tokens) {
      if (!addExistingToken(token, &history)) return false;
    }
    for (const auto& event : events) {
      if (!addEvent(event, &history)) return false;
    }
    return canChooseCreators(&history);
  }

  std::vector<EventID> creatorEvents(const TokenID token) const {
    const auto creatorsIterator = alternativeCreators_.find(token);
    if (creatorsIterator != alternativeCreators_.end()) return creatorsIterator->second;
    return {tokenIDsToCreatorEvents_.at(token)};
  }

  std::vector<EventID> lastEventsBefore(const std::vector<TokenID>& sortedTokens) const {
    std::vector<EventID> result;
    for (const auto& token : sortedTokens) {
      // With several creators, which event made the token depends on the history.
      if (alternativeCreators_.count(token)) continue;
      const EventID creator = tokenIDsToCreatorEvents_.at(token);
      if (creator == 0 || std::find(result.begin(), result.end(), creator) != result.end()) continue;
      const auto& outputs = events_[creator].outputTokens;
      if (std::all_of(outputs.begin(), outputs.end(), [&sortedTokens](const TokenID& output) {
            return std::binary_search(sortedTokens.begin(), sortedTokens.end(), output);
          })) {
        result.push_back(creator);
      }
    }
    return result;
  }

  std::vector<TokenID> contextTokens(const std::vector<TokenID>& tokens) const {
    if (!isSpacelikeEvolution_ || separationTrackingMethod_ == SeparationTrackingMethod::None) return {};

    // The smallest history that creates the tokens: its events are the destroyers chosen by the creators of the
    // tokens, because every event other than the initial one destroys at least one token.
    std::unordered_set<TokenID> destroyedTokens;
    std::unordered_set<EventID> historyEvents = {0};
    for (const auto& token : tokens) {
      for (const auto& tokenAndChosenEvent : destroyerChoices_.at(tokenIDsToCreatorEvents_.at(token))) {
        destroyedTokens.insert(tokenAndChosenEvent.first);
        historyEvents.insert(tokenAndChosenEvent.second);
      }
    }

    std::vector<TokenID> result;
    for (const auto& event : historyEvents) {
      for (const auto& outputToken : events_[event].outputTokens) {
        if (!destroyedTokens.count(outputToken) &&
            std::find(tokens.begin(), tokens.end(), outputToken) == tokens.end()) {
          result.push_back(outputToken);
        }
      }
    }
    std::sort(result.begin(), result.end());
    return result;
  }

  const std::vector<Event>& events() const { return events_; }

  size_t eventsCount() const { return events_.size() - 1; }

  std::vector<TokenID> allTokenIDs() const { return idsRange(0, tokenIDsToCreatorEvents_.size()); }

  size_t tokenCount() const { return tokenIDsToCreatorEvents_.size(); }

  Generation tokenGeneration(const TokenID id) const { return events_[tokenIDsToCreatorEvents_[id]].generation; }

  Generation largestGeneration() const { return largestGeneration_; }

  SeparationType tokenSeparation(const TokenID first, const TokenID second) const {
    if (!isSpacelikeEvolution_ || separationTrackingMethod_ == SeparationTrackingMethod::None) {
      // This approach does not work with branchlike or timelike rules.
      // For example, if a branchlike rule merges two branches and generates multiple tokens, this approach will not be
      // able to determine that the output tokens are spacelike separated.
      return SeparationType::Unknown;
    } else if (first == second) {
      return SeparationType::Identical;
    }

    if (!hasUniqueHistory(first) || !hasUniqueHistory(second)) {
      // The tokens exist together if they do for some choice of the creators of the tokens with several creators.
      // Timelike and branchlike separations are not told apart in this case.
      return existTogether(first, second) ? SeparationType::Spacelike : SeparationType::Branchlike;
    }

    const auto& firstDestroyerChoices = destroyerChoices_.at(tokenIDsToCreatorEvents_.at(first));
    const auto& secondDestroyerChoices = destroyerChoices_.at(tokenIDsToCreatorEvents_.at(second));

    if (firstDestroyerChoices.count(second) || secondDestroyerChoices.count(first)) {
      // This implies one token is required for another one to be possible. So, they are causally related.
      return SeparationType::Timelike;
    }

    for (const auto& firstTokenAndChosenEvent : firstDestroyerChoices) {
      const auto& token = firstTokenAndChosenEvent.first;
      const auto& chosenEvent = firstTokenAndChosenEvent.second;
      if (secondDestroyerChoices.count(token) && secondDestroyerChoices.at(token) != chosenEvent) {
        // Both `first` and `second` tokens require a particular destroyer event to be chosen for `token` to exist.
        // However, these destroyer events have to be different (`chosenEvent` and `secondDestroyerChoices.at(token)`).
        // So, the tokens are on different multihistory branches.
        return SeparationType::Branchlike;
      }
    }

    return SeparationType::Spacelike;
  }

  uint64_t destroyerEventsCount(const TokenID id) const { return tokenIDsToDestroyerEventsCount_[id]; }

 private:
  std::vector<TokenID> createTokens(const EventID creatorEvent, const int count) {
    const size_t beginIndex = tokenIDsToCreatorEvents_.size();
    tokenIDsToCreatorEvents_.insert(tokenIDsToCreatorEvents_.end(), count, creatorEvent);
    tokenIDsToDestroyerEventsCount_.insert(tokenIDsToDestroyerEventsCount_.end(), count, 0);
    return idsRange(beginIndex, tokenIDsToCreatorEvents_.size());
  }

  void incrementDestroyerEventsCount(const std::vector<TokenID>& inputTokens) {
    for (const auto& id : inputTokens) {
      ++tokenIDsToDestroyerEventsCount_[id];
    }
  }

  static std::vector<TokenID> idsRange(const TokenID beginIndex, const TokenID endIndex) {
    std::vector<TokenID> result;
    result.reserve(endIndex - beginIndex);
    for (TokenID i = beginIndex; i < endIndex; ++i) {
      result.push_back(i);
    }
    return result;
  }

  Generation newEventGeneration(const std::vector<TokenID>& inputTokens) const {
    Generation newEventGeneration = 0;
    for (const auto& inputToken : inputTokens) {
      newEventGeneration = std::max(newEventGeneration, events_[tokenIDsToCreatorEvents_[inputToken]].generation + 1);
    }
    return newEventGeneration;
  }

  bool hasUniqueHistory(const TokenID token) const {
    if (alternativeCreators_.empty()) return true;
    if (!isSpacelikeEvolution_ || separationTrackingMethod_ == SeparationTrackingMethod::None) return true;
    return !alternativeCreators_.count(token) && !hasAlternativeHistories_[tokenIDsToCreatorEvents_[token]];
  }

  size_t creatorsCount(const TokenID token) const {
    const auto creatorsIterator = alternativeCreators_.find(token);
    return creatorsIterator != alternativeCreators_.end() ? creatorsIterator->second.size() : 1;
  }

  bool existTogether(const TokenID first, const TokenID second) const {
    const auto tokens = std::minmax(first, second);
    const int64_t creatorsCountSum = static_cast<int64_t>(creatorsCount(first) + creatorsCount(second));
    {
      std::shared_lock<std::shared_mutex> lock(tokensExistTogetherCacheMutex_);
      const auto cacheIterator = tokensExistTogetherCache_.find(tokens);
      if (cacheIterator != tokensExistTogetherCache_.end()) {
        if (cacheIterator->second == -1) return true;
        if (cacheIterator->second == creatorsCountSum) return false;
      }
    }
    const bool result = canHappenTogether({}, {first, second});
    std::unique_lock<std::shared_mutex> lock(tokensExistTogetherCacheMutex_);
    tokensExistTogetherCache_[tokens] = result ? -1 : creatorsCountSum;
    return result;
  }

  // The event should be in the history: the destroyers its choices require are chosen. False if that contradicts the
  // history, which is then left with a part of the choices.
  bool addEvent(const EventID event, PartialHistory* history) const {
    for (const auto& tokenAndChosenEvent : destroyerChoices_.at(event)) {
      const auto& token = tokenAndChosenEvent.first;
      if (history->existingTokens.count(token)) return false;
      const auto insertion = history->destroyers.insert(tokenAndChosenEvent);
      if (!insertion.second) {
        if (insertion.first->second != tokenAndChosenEvent.second) return false;
      } else {
        history->destroyedTokens.push_back(token);
        if (alternativeCreators_.count(token)) history->tokensNeedingCreators.push_back(token);
      }
    }
    return true;
  }

  // Whether addEvent would be true.
  bool canAddEvent(const EventID event, const PartialHistory& history) const {
    for (const auto& tokenAndChosenEvent : destroyerChoices_.at(event)) {
      if (history.existingTokens.count(tokenAndChosenEvent.first)) return false;
      const auto destroyerIterator = history.destroyers.find(tokenAndChosenEvent.first);
      if (destroyerIterator != history.destroyers.end() && destroyerIterator->second != tokenAndChosenEvent.second) {
        return false;
      }
    }
    return true;
  }

  // Whether the history already has the event: its inputs are destroyed by it.
  bool isEventInHistory(const EventID event, const PartialHistory& history) const {
    const auto& inputs = events_[event].inputTokens;
    // The initial event is in every history.
    if (inputs.empty()) return true;
    const auto destroyerIterator = history.destroyers.find(inputs.front());
    return destroyerIterator != history.destroyers.end() && destroyerIterator->second == event;
  }

  bool addCreator(const TokenID token, const EventID creator, PartialHistory* history) const {
    history->creators[token] = creator;
    history->tokensWithCreators.push_back(token);
    return addEvent(creator, history);
  }

  // The token should exist after the history. False if that contradicts the history.
  bool addExistingToken(const TokenID token, PartialHistory* history) const {
    if (history->destroyers.count(token)) return false;
    if (!history->existingTokens.insert(token).second) return true;
    if (alternativeCreators_.count(token)) {
      history->tokensNeedingCreators.push_back(token);
      return true;
    }
    return addEvent(tokenIDsToCreatorEvents_.at(token), history);
  }

  // Whether creators can be chosen for all tokens of the history that need one. The creators of one token are never
  // in one history, so no token is created twice, and the chosen events cannot depend on each other in a loop,
  // because a token only gets a creator that is not in any history with its other creators. If false, the history is
  // left with a part of the choices.
  bool canChooseCreators(PartialHistory* history) const {
    // The creators that are the only ones possible are chosen first, so that a contradiction is found before the
    // creators that have nothing to do with it are tried.
    TokenID tokenToChoose = -1;
    bool isChanged = true;
    while (isChanged) {
      isChanged = false;
      tokenToChoose = -1;
      size_t fewestCreatorsCount = std::numeric_limits<size_t>::max();
      for (size_t index = 0; index < history->tokensNeedingCreators.size(); ++index) {
        const TokenID token = history->tokensNeedingCreators[index];
        if (history->creators.count(token)) continue;
        EventID possibleCreator = -1;
        size_t possibleCreatorsCount = 0;
        for (const auto& creator : alternativeCreators_.at(token)) {
          if (isEventInHistory(creator, *history)) {
            // The other creators are never in one history with it.
            possibleCreator = creator;
            possibleCreatorsCount = 1;
            break;
          }
          if (canAddEvent(creator, *history)) {
            possibleCreator = creator;
            ++possibleCreatorsCount;
          }
        }
        if (possibleCreatorsCount == 0) return false;
        if (possibleCreatorsCount == 1) {
          if (!addCreator(token, possibleCreator, history)) return false;
          isChanged = true;
        } else if (possibleCreatorsCount < fewestCreatorsCount) {
          fewestCreatorsCount = possibleCreatorsCount;
          tokenToChoose = token;
        }
      }
    }
    if (tokenToChoose == -1) return true;

    const size_t destroyedTokensCount = history->destroyedTokens.size();
    const size_t tokensWithCreatorsCount = history->tokensWithCreators.size();
    const size_t tokensNeedingCreatorsCount = history->tokensNeedingCreators.size();
    for (const auto& creator : alternativeCreators_.at(tokenToChoose)) {
      if (!canAddEvent(creator, *history)) continue;
      if (addCreator(tokenToChoose, creator, history) && canChooseCreators(history)) return true;
      // Undo the choices made for this creator.
      for (size_t index = destroyedTokensCount; index < history->destroyedTokens.size(); ++index) {
        history->destroyers.erase(history->destroyedTokens[index]);
      }
      history->destroyedTokens.resize(destroyedTokensCount);
      for (size_t index = tokensWithCreatorsCount; index < history->tokensWithCreators.size(); ++index) {
        history->creators.erase(history->tokensWithCreators[index]);
      }
      history->tokensWithCreators.resize(tokensWithCreatorsCount);
      history->tokensNeedingCreators.resize(tokensNeedingCreatorsCount);
    }
    return false;
  }

  // append prerequisites of the most recently added event to destroyerChoices_
  void addLastEventDestroyerChoices() {
    if (!isSpacelikeEvolution_) return;  // only spacelike evolutions are supported at the moment
    const auto& lastEvent = events_.back();
    std::unordered_map<TokenID, EventID> newDestroyerChoices;
    bool hasAlternativeHistories = false;

    // For lastEvent to exist, its direct prerequisites have to exist as well. So, merge the destroyer choices from
    // creator events of all inputs to the lastEvent.
    for (const auto& inputToken : lastEvent.inputTokens) {
      // the input token itself needs to be destroyed by `lastEvent`.
      newDestroyerChoices[inputToken] = events_.size() - 1;
      if (alternativeCreators_.count(inputToken)) {
        // Which choices the token requires depends on its creator, see canChooseCreators.
        hasAlternativeHistories = true;
        continue;
      }
      const auto& inputEvent = tokenIDsToCreatorEvents_.at(inputToken);
      if (hasAlternativeHistories_.at(inputEvent)) hasAlternativeHistories = true;
      for (const auto& inputEventTokenAndChosenEvent : destroyerChoices_.at(inputEvent)) {
        const auto& token = inputEventTokenAndChosenEvent.first;
        const auto& chosenEvent = inputEventTokenAndChosenEvent.second;
        if (newDestroyerChoices.count(token) && newDestroyerChoices.at(token) != chosenEvent) {
          // the prerequisite events for the `lastEvent` have inconsistent requirements. The lastEvent is not spacelike.
          isSpacelikeEvolution_ = false;
          destroyerChoices_.clear();
          hasAlternativeHistories_.clear();
          return;
        }
        newDestroyerChoices[token] = chosenEvent;
      }
    }
    destroyerChoices_.emplace_back(newDestroyerChoices);
    hasAlternativeHistories_.push_back(hasAlternativeHistories);
  }
};

TokenEventGraph::TokenEventGraph(const int initialTokenCount, const SeparationTrackingMethod separationTrackingMethod)
    : implementation_(std::make_shared<Implementation>(initialTokenCount, separationTrackingMethod)) {}

std::vector<TokenID> TokenEventGraph::addEvent(const RuleID ruleID,
                                               const std::vector<TokenID>& inputTokens,
                                               const int outputTokenCount) {
  return implementation_->addEvent(ruleID, inputTokens, outputTokenCount);
}

void TokenEventGraph::addEventWithExistingOutputs(const RuleID ruleID,
                                                  const std::vector<TokenID>& inputTokens,
                                                  const std::vector<TokenID>& outputTokens) {
  implementation_->addEventWithExistingOutputs(ruleID, inputTokens, outputTokens);
}

std::vector<TokenID> TokenEventGraph::addEventWithAlternativeOutputs(const RuleID ruleID,
                                                                     const std::vector<TokenID>& inputTokens,
                                                                     const std::vector<TokenID>& outputTokens) {
  return implementation_->addEventWithAlternativeOutputs(ruleID, inputTokens, outputTokens);
}

std::vector<TokenID> TokenEventGraph::contextTokens(const std::vector<TokenID>& tokens) const {
  return implementation_->contextTokens(tokens);
}

bool TokenEventGraph::hasUniqueHistory(const std::vector<TokenID>& tokens) const {
  return implementation_->hasUniqueHistory(tokens);
}

bool TokenEventGraph::canHappenTogether(const std::vector<EventID>& events, const std::vector<TokenID>& tokens) const {
  return implementation_->canHappenTogether(events, tokens);
}

std::vector<EventID> TokenEventGraph::creatorEvents(const TokenID token) const {
  return implementation_->creatorEvents(token);
}

std::vector<EventID> TokenEventGraph::lastEventsBefore(const std::vector<TokenID>& sortedTokens) const {
  return implementation_->lastEventsBefore(sortedTokens);
}

const std::vector<Event>& TokenEventGraph::events() const { return implementation_->events(); }

size_t TokenEventGraph::eventsCount() const { return implementation_->eventsCount(); }

std::vector<TokenID> TokenEventGraph::allTokenIDs() const { return implementation_->allTokenIDs(); }

size_t TokenEventGraph::tokenCount() const { return implementation_->tokenCount(); }

Generation TokenEventGraph::tokenGeneration(const TokenID id) const { return implementation_->tokenGeneration(id); }

Generation TokenEventGraph::largestGeneration() const { return implementation_->largestGeneration(); }

SeparationType TokenEventGraph::tokenSeparation(const TokenID first, const TokenID second) const {
  return implementation_->tokenSeparation(first, second);
}

uint64_t TokenEventGraph::destroyerEventsCount(const TokenID id) const {
  return implementation_->destroyerEventsCount(id);
}
}  // namespace SetReplace
