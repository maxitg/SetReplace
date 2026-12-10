#include "TokenEventGraph.hpp"

#include <algorithm>
#include <limits>
#include <memory>
#include <mutex>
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

  // The tokens in destroyerChoices_ of the events that have several creators: a history with the event has one of
  // the creators of each of them. Addressed by event IDs.
  std::vector<std::vector<TokenID>> tokensNeedingCreators_;

  // A history that is being searched for: the events that should be in it, the tokens that should exist after it,
  // and the creators that are still possible for the tokens with several creators that the history destroys or that
  // should exist. A token with one possible creator has that creator in the history.
  struct PartialHistory {
    std::vector<EventID> events;
    std::vector<TokenID> existingTokens;
    std::unordered_map<TokenID, std::vector<EventID>> possibleCreators;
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

  // What is known about whether two events are alternatives, that is, are never in one history. NotShown is the
  // answer of the rules of areShownAlternatives, which do not find all alternatives.
  enum class AlternativesKnowledge : uint64_t { Unknown = 0, NotShown = 1, Alternatives = 2, NotAlternatives = 3 };

  // AlternativesKnowledge of the pairs of an event with the events before it: by event while few pairs are known,
  // and two bits for each event once that takes less memory.
  struct AlternativesKnowledgeRow {
    std::unordered_map<EventID, AlternativesKnowledge> few;
    std::vector<uint64_t> all;
  };

  // AlternativesKnowledge of the event pairs, in the row of the event with the larger ID. The creators of the inputs
  // of an event never change, so the histories with the event do not either, and what is known stays true.
  mutable std::vector<AlternativesKnowledgeRow> alternativesKnowledge_;

  // Whether events are shown to never be in a history after which a token exists, by tokens: two bits for each event,
  // 1 if it is not shown and 2 if it is. That only depends on the creators of the token, so it is forgotten if the
  // token gets another one. Everything is forgotten if this takes more than maxNeverAfterKnowledgeSize_ numbers.
  mutable std::unordered_map<TokenID, std::vector<uint64_t>> neverAfterKnowledge_;
  mutable size_t neverAfterKnowledgeSize_ = 0;
  static constexpr size_t maxNeverAfterKnowledgeSize_ = 1 << 23;

  // For alternativesKnowledge_ and neverAfterKnowledge_, see tokensExistTogetherCacheMutex_.
  mutable std::mutex alternativesMutex_;

  // The rules that show alternatives follow the events back to the initial one. Histories longer than this are left
  // to the search, so that the stack of a matcher thread is not exhausted.
  static constexpr int maxAlternativesRulesDepth_ = 512;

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
      tokensNeedingCreators_.emplace_back();
      hasAlternativeHistories_.push_back(false);
    }
  }

  std::vector<TokenID> setLastEventAlternativeOutputs(const std::vector<TokenID>& outputTokens) {
    const Event event = events_.back();
    const EventID eventID = static_cast<EventID>(events_.size() - 1);
    std::vector<TokenID> allOutputTokens = outputTokens;
    for (auto& token : allOutputTokens) {
      if (token < 0) {
        token = createTokens(eventID, 1).front();
      } else {
        auto& creators = alternativeCreators_[token];
        if (creators.empty()) creators.push_back(tokenIDsToCreatorEvents_[token]);
        creators.push_back(eventID);
        const auto knowledgeIterator = neverAfterKnowledge_.find(token);
        if (knowledgeIterator != neverAfterKnowledge_.end()) {
          neverAfterKnowledgeSize_ -= knowledgeIterator->second.size();
          neverAfterKnowledge_.erase(knowledgeIterator);
        }
      }
    }
    // The members of Event are constant.
    events_.pop_back();
    events_.push_back({event.rule, event.inputTokens, allOutputTokens, event.generation});
    return allOutputTokens;
  }

  bool hasUniqueHistory(const std::vector<TokenID>& tokens) const {
    return std::all_of(tokens.begin(), tokens.end(), [this](const TokenID& token) { return hasUniqueHistory(token); });
  }

  bool canHappenTogether(const std::vector<EventID>& events, const std::vector<TokenID>& tokens) const {
    if (!isSpacelikeEvolution_ || separationTrackingMethod_ == SeparationTrackingMethod::None) return false;

    // The search is fast if there is nothing to choose.
    const bool hasChoices =
        !hasUniqueHistory(tokens) || std::any_of(events.begin(), events.end(), [this](const EventID& event) {
          return hasAlternativeHistories_[event];
        });
    if (!hasChoices) return isInUniqueHistory(events, tokens);

    // The rules and the search both use what is known about alternatives.
    std::lock_guard<std::mutex> lock(alternativesMutex_);
    // The search is slowest if there is no such history, which the rules usually show without it.
    if (areShownNeverTogether(events, tokens)) return false;
    const bool isEventPair = events.size() == 2 && tokens.empty() && events.front() != events.back();
    if (isEventPair && alternativesKnowledge(events.front(), events.back()) == AlternativesKnowledge::NotAlternatives) {
      return true;
    }
    const bool result = isInSomeHistory(events, tokens);
    if (isEventPair) {
      setAlternativesKnowledge(events.front(),
                               events.back(),
                               result ? AlternativesKnowledge::NotAlternatives : AlternativesKnowledge::Alternatives);
    }
    return result;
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

  // Whether predicate is true for all creators of the token.
  template <typename Predicate>
  bool allCreators(const TokenID token, const Predicate& predicate) const {
    const auto creatorsIterator = alternativeCreators_.find(token);
    if (creatorsIterator == alternativeCreators_.end()) return predicate(tokenIDsToCreatorEvents_[token]);
    return std::all_of(creatorsIterator->second.begin(), creatorsIterator->second.end(), predicate);
  }

  AlternativesKnowledge alternativesKnowledge(const EventID first, const EventID second) const {
    const auto events = std::minmax(first, second);
    if (static_cast<size_t>(events.second) >= alternativesKnowledge_.size()) return AlternativesKnowledge::Unknown;
    const auto& row = alternativesKnowledge_[events.second];
    if (!row.all.empty()) {
      return static_cast<AlternativesKnowledge>((row.all[events.first / 32] >> (2 * (events.first % 32))) & 3);
    }
    const auto knowledgeIterator = row.few.find(events.first);
    return knowledgeIterator != row.few.end() ? knowledgeIterator->second : AlternativesKnowledge::Unknown;
  }

  void setAlternativesKnowledge(const EventID first,
                                const EventID second,
                                const AlternativesKnowledge knowledge) const {
    const auto events = std::minmax(first, second);
    if (static_cast<size_t>(events.second) >= alternativesKnowledge_.size()) {
      alternativesKnowledge_.resize(events_.size());
    }
    auto& row = alternativesKnowledge_[events.second];
    const auto setBits = [&row](const EventID event, const AlternativesKnowledge eventKnowledge) {
      auto& bits = row.all[event / 32];
      const int shift = 2 * (event % 32);
      bits = (bits & ~(static_cast<uint64_t>(3) << shift)) | (static_cast<uint64_t>(eventKnowledge) << shift);
    };
    if (!row.all.empty()) {
      setBits(events.first, knowledge);
      return;
    }
    row.few[events.first] = knowledge;
    // An entry by event takes about as much memory as the bits of 256 events.
    if (row.few.size() > static_cast<size_t>(events.second) / 256 + 8) {
      row.all.resize(events.second / 32 + 1, 0);
      for (const auto& eventAndKnowledge : row.few) {
        setBits(eventAndKnowledge.first, eventAndKnowledge.second);
      }
      row.few = {};
    }
  }

  // Whether the two events require different destroyers for some token, so they are alternatives. If the choices of
  // both events are complete (they have no alternative histories), there are no other alternatives.
  bool haveDifferentDestroyerChoices(const EventID first, const EventID second) const {
    const auto* fewerChoices = &destroyerChoices_[first];
    const auto* moreChoices = &destroyerChoices_[second];
    if (fewerChoices->size() > moreChoices->size()) std::swap(fewerChoices, moreChoices);
    for (const auto& tokenAndChosenEvent : *fewerChoices) {
      const auto otherChoiceIterator = moreChoices->find(tokenAndChosenEvent.first);
      if (otherChoiceIterator != moreChoices->end() && otherChoiceIterator->second != tokenAndChosenEvent.second) {
        return true;
      }
    }
    return false;
  }

  // Whether the events are alternatives because they require different destroyers for some token, or because every
  // creator of some input of one of them is such an alternative of the other one: a history with an event has a
  // creator of each of its inputs. This takes no search, but it does not find the alternatives for which the creators
  // of several tokens have to be chosen together.
  bool areShownAlternatives(const EventID first, const EventID second, const int depth = 0) const {
    // The initial event is in every history.
    if (first == second || first == 0 || second == 0) return false;
    const auto known = alternativesKnowledge(first, second);
    if (known != AlternativesKnowledge::Unknown) return known == AlternativesKnowledge::Alternatives;

    bool result = haveDifferentDestroyerChoices(first, second);
    if (!result) {
      // What is not known is not saved, because it is not what the rules would say.
      if (depth >= maxAlternativesRulesDepth_) return false;
      // The choices of an event without alternative histories already have the choices of the creators of its inputs.
      result = (hasAlternativeHistories_[first] && isSomeInputShownNeverMadeWith(first, second, depth + 1)) ||
               (hasAlternativeHistories_[second] && isSomeInputShownNeverMadeWith(second, first, depth + 1));
    }
    setAlternativesKnowledge(
        first, second, result ? AlternativesKnowledge::Alternatives : AlternativesKnowledge::NotShown);
    return result;
  }

  bool isSomeInputShownNeverMadeWith(const EventID event, const EventID otherEvent, const int depth) const {
    const auto& inputs = events_[event].inputTokens;
    return std::any_of(inputs.begin(), inputs.end(), [this, &otherEvent, &depth](const TokenID& input) {
      return allCreators(input, [this, &otherEvent, &depth](const EventID& creator) {
        return areShownAlternatives(creator, otherEvent, depth);
      });
    });
  }

  // Whether the event is shown to never be in a history after which the token exists: such a history would have an
  // event with the token as an input after it, so the rules are the ones of areShownAlternatives.
  bool isShownNeverBefore(const EventID event, const TokenID token, const int depth = 0) const {
    if (event == 0) return false;
    const size_t index = static_cast<size_t>(event) / 32;
    const int shift = 2 * (event % 32);
    {
      const auto knowledgeIterator = neverAfterKnowledge_.find(token);
      if (knowledgeIterator != neverAfterKnowledge_.end() && index < knowledgeIterator->second.size()) {
        const uint64_t known = (knowledgeIterator->second[index] >> shift) & 3;
        if (known) return known == 2;
      }
    }

    // Every history with the event destroys the token, or none of them has a creator of the token.
    bool result = destroyerChoices_[event].count(token) || allCreators(token, [this, &event](const EventID& creator) {
                    return areShownAlternatives(creator, event);
                  });
    if (!result && hasAlternativeHistories_[event]) {
      if (depth >= maxAlternativesRulesDepth_) return false;
      const auto& inputs = events_[event].inputTokens;
      result = std::any_of(inputs.begin(), inputs.end(), [this, &token, &depth](const TokenID& input) {
        return allCreators(input, [this, &token, &depth](const EventID& creator) {
          return isShownNeverBefore(creator, token, depth + 1);
        });
      });
    }

    if (neverAfterKnowledgeSize_ > maxNeverAfterKnowledgeSize_) {
      neverAfterKnowledge_.clear();
      neverAfterKnowledgeSize_ = 0;
    }
    auto& knowledge = neverAfterKnowledge_[token];
    if (index >= knowledge.size()) {
      neverAfterKnowledgeSize_ += events_.size() / 32 + 1 - knowledge.size();
      knowledge.resize(events_.size() / 32 + 1, 0);
    }
    knowledge[index] |= static_cast<uint64_t>(result ? 2 : 1) << shift;
    return result;
  }

  // Whether the rules of areShownAlternatives show that no history has the events and the tokens after it.
  bool areShownNeverTogether(const std::vector<EventID>& events, const std::vector<TokenID>& tokens) const {
    for (size_t first = 0; first < events.size(); ++first) {
      for (size_t second = first + 1; second < events.size(); ++second) {
        if (areShownAlternatives(events[first], events[second])) return true;
      }
    }
    for (size_t first = 0; first < tokens.size(); ++first) {
      for (const auto& event : events) {
        if (isShownNeverBefore(event, tokens[first])) return true;
      }
      // A token never exists with another one if none of its creators is in a history after which the other one does.
      for (size_t second = 0; second < tokens.size(); ++second) {
        if (first != second && allCreators(tokens[first], [this, &tokens, &second](const EventID& creator) {
              return isShownNeverBefore(creator, tokens[second]);
            })) {
          return true;
        }
      }
    }
    return false;
  }

  // Whether the events and the creators of the tokens are in one history after which the tokens exist, if each of
  // them has one smallest history. Unlike isInSomeHistory, does not use what is known about alternatives.
  bool isInUniqueHistory(const std::vector<EventID>& events, const std::vector<TokenID>& tokens) const {
    std::vector<EventID> allEvents = events;
    for (const auto& token : tokens) {
      allEvents.push_back(tokenIDsToCreatorEvents_[token]);
    }
    for (size_t first = 0; first < allEvents.size(); ++first) {
      for (const auto& token : tokens) {
        if (destroyerChoices_[allEvents[first]].count(token)) return false;
      }
      for (size_t second = first + 1; second < allEvents.size(); ++second) {
        if (haveDifferentDestroyerChoices(allEvents[first], allEvents[second])) return false;
      }
    }
    return true;
  }

  // Searches for a history with the events after which the tokens exist.
  bool isInSomeHistory(const std::vector<EventID>& events, const std::vector<TokenID>& tokens) const {
    PartialHistory history;
    history.existingTokens = tokens;
    std::vector<EventID> eventsToAdd = events;
    for (const auto& token : tokens) {
      if (!alternativeCreators_.count(token)) eventsToAdd.push_back(tokenIDsToCreatorEvents_[token]);
    }
    if (!addEvents(&eventsToAdd, &history)) return false;
    for (const auto& token : tokens) {
      if (!addTokenNeedingCreator(token, &history, &eventsToAdd)) return false;
    }
    return addEvents(&eventsToAdd, &history) && canChooseCreators(history);
  }

  // The events should be in the history, with the events that become the only possible creators of tokens because of
  // that. False if there is no such history. Uses eventsToAdd for the events that are not added yet.
  bool addEvents(std::vector<EventID>* eventsToAdd, PartialHistory* history) const {
    while (!eventsToAdd->empty()) {
      const EventID event = eventsToAdd->back();
      eventsToAdd->pop_back();
      if (std::find(history->events.begin(), history->events.end(), event) != history->events.end()) continue;
      if (!canAddEvent(event, *history)) return false;
      history->events.push_back(event);

      for (auto& tokenAndCreators : history->possibleCreators) {
        auto& creators = tokenAndCreators.second;
        if (std::find(creators.begin(), creators.end(), event) != creators.end()) {
          // The creators of a token are alternatives.
          creators = {event};
          continue;
        }
        const size_t creatorsCount = creators.size();
        creators.erase(
            std::remove_if(creators.begin(),
                           creators.end(),
                           [this, &event](const EventID& creator) { return areShownAlternatives(creator, event); }),
            creators.end());
        if (creators.empty()) return false;
        if (creators.size() == 1 && creatorsCount > 1) eventsToAdd->push_back(creators.front());
      }

      for (const auto& token : tokensNeedingCreators_[event]) {
        if (!addTokenNeedingCreator(token, history, eventsToAdd)) return false;
      }
    }
    return true;
  }

  // Whether the event is not known to contradict the history: it is not shown to be an alternative of its events,
  // and is not shown to never be in a history after which its tokens exist.
  bool canAddEvent(const EventID event, const PartialHistory& history) const {
    return std::none_of(
               history.events.begin(),
               history.events.end(),
               [this, &event](const EventID& historyEvent) { return areShownAlternatives(event, historyEvent); }) &&
           std::none_of(history.existingTokens.begin(),
                        history.existingTokens.end(),
                        [this, &event](const TokenID& token) { return isShownNeverBefore(event, token); });
  }

  // If the token has several creators, the history should have one of them. False if none is possible.
  bool addTokenNeedingCreator(const TokenID token, PartialHistory* history, std::vector<EventID>* eventsToAdd) const {
    const auto creatorsIterator = alternativeCreators_.find(token);
    if (creatorsIterator == alternativeCreators_.end() || history->possibleCreators.count(token)) return true;
    std::vector<EventID> possibleCreators;
    for (const auto& creator : creatorsIterator->second) {
      if (std::find(history->events.begin(), history->events.end(), creator) != history->events.end()) {
        // The creators of a token are alternatives.
        possibleCreators = {creator};
        break;
      }
      if (canAddEvent(creator, *history)) possibleCreators.push_back(creator);
    }
    if (possibleCreators.empty()) return false;
    if (possibleCreators.size() == 1) eventsToAdd->push_back(possibleCreators.front());
    history->possibleCreators.insert({token, std::move(possibleCreators)});
    return true;
  }

  // Whether creators can be chosen for all tokens of the history that need one. The creators of one token are never
  // in one history, so no token is created twice, and the chosen events cannot depend on each other in a loop,
  // because a token only gets a creator that is not in any history with its other creators.
  bool canChooseCreators(const PartialHistory& history) const {
    // The token with the fewest possible creators is chosen first, so that a contradiction is found before the
    // creators that have nothing to do with it are tried.
    const std::vector<EventID>* fewestCreators = nullptr;
    TokenID tokenToChoose = -1;
    for (const auto& tokenAndCreators : history.possibleCreators) {
      const auto& creators = tokenAndCreators.second;
      if (creators.size() > 1 && (!fewestCreators || creators.size() < fewestCreators->size())) {
        fewestCreators = &creators;
        tokenToChoose = tokenAndCreators.first;
      }
    }
    // Every token has its only possible creator in the history, and no event of the history contradicts another one.
    if (!fewestCreators) return true;

    for (const auto& creator : *fewestCreators) {
      PartialHistory historyWithCreator = history;
      historyWithCreator.possibleCreators[tokenToChoose] = {creator};
      std::vector<EventID> eventsToAdd = {creator};
      if (addEvents(&eventsToAdd, &historyWithCreator) && canChooseCreators(historyWithCreator)) return true;
    }
    return false;
  }

  // append prerequisites of the most recently added event to destroyerChoices_
  void addLastEventDestroyerChoices() {
    if (!isSpacelikeEvolution_) return;  // only spacelike evolutions are supported at the moment
    const auto& lastEvent = events_.back();
    std::unordered_map<TokenID, EventID> newDestroyerChoices;
    std::vector<TokenID> newTokensNeedingCreators;
    bool hasAlternativeHistories = false;

    // For lastEvent to exist, its direct prerequisites have to exist as well. So, merge the destroyer choices from
    // creator events of all inputs to the lastEvent.
    for (const auto& inputToken : lastEvent.inputTokens) {
      // the input token itself needs to be destroyed by `lastEvent`.
      newDestroyerChoices[inputToken] = events_.size() - 1;
      if (alternativeCreators_.count(inputToken)) {
        // Which choices the token requires depends on its creator, see canChooseCreators.
        hasAlternativeHistories = true;
        newTokensNeedingCreators.push_back(inputToken);
        continue;
      }
      const auto& inputEvent = tokenIDsToCreatorEvents_.at(inputToken);
      if (hasAlternativeHistories_.at(inputEvent)) hasAlternativeHistories = true;
      const auto& inputEventTokens = tokensNeedingCreators_.at(inputEvent);
      newTokensNeedingCreators.insert(newTokensNeedingCreators.end(), inputEventTokens.begin(), inputEventTokens.end());
      for (const auto& inputEventTokenAndChosenEvent : destroyerChoices_.at(inputEvent)) {
        const auto& token = inputEventTokenAndChosenEvent.first;
        const auto& chosenEvent = inputEventTokenAndChosenEvent.second;
        if (newDestroyerChoices.count(token) && newDestroyerChoices.at(token) != chosenEvent) {
          // the prerequisite events for the `lastEvent` have inconsistent requirements. The lastEvent is not spacelike.
          isSpacelikeEvolution_ = false;
          destroyerChoices_.clear();
          tokensNeedingCreators_.clear();
          hasAlternativeHistories_.clear();
          return;
        }
        newDestroyerChoices[token] = chosenEvent;
      }
    }
    // The inputs can have the same events before them.
    std::sort(newTokensNeedingCreators.begin(), newTokensNeedingCreators.end());
    newTokensNeedingCreators.erase(std::unique(newTokensNeedingCreators.begin(), newTokensNeedingCreators.end()),
                                   newTokensNeedingCreators.end());
    destroyerChoices_.emplace_back(newDestroyerChoices);
    tokensNeedingCreators_.emplace_back(newTokensNeedingCreators);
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

std::vector<TokenID> TokenEventGraph::setLastEventAlternativeOutputs(const std::vector<TokenID>& outputTokens) {
  return implementation_->setLastEventAlternativeOutputs(outputTokens);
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
