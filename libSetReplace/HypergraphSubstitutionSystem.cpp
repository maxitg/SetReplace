#include "HypergraphSubstitutionSystem.hpp"

#include <algorithm>
#include <functional>
#include <limits>
#include <memory>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace SetReplace {
namespace {
// splitmix64
uint64_t mix(uint64_t value) {
  value += 0x9e3779b97f4a7c15;
  value = (value ^ (value >> 30)) * 0xbf58476d1ce4e5b9;
  value = (value ^ (value >> 27)) * 0x94d049bb133111eb;
  return value ^ (value >> 31);
}

struct SequenceHash {
  template <typename Sequence>
  uint64_t operator()(const Sequence& sequence) const {
    uint64_t result = sequence.size();
    for (const auto& value : sequence) {
      result = mix(result ^ static_cast<uint64_t>(value));
    }
    return result;
  }
};

struct RuleAndTokensHash {
  uint64_t operator()(const std::pair<RuleID, std::vector<TokenID>>& ruleAndTokens) const {
    return mix(SequenceHash()(ruleAndTokens.second) ^ static_cast<uint64_t>(ruleAndTokens.first));
  }
};

struct PositionAndAtomHash {
  uint64_t operator()(const std::pair<size_t, Atom>& positionAndAtom) const {
    return mix(mix(positionAndAtom.first) ^ static_cast<uint64_t>(positionAndAtom.second));
  }
};
}  // namespace

class HypergraphSubstitutionSystem::Implementation {
 private:
  // Rules cannot be changed during evaluation as the previously found and kept matches will become invalid.
  // If rules do need to be changed, create another instance of HypergraphSubstitutionSystem and copy the tokens over.
  const std::vector<Rule> rules_;

  // Determines the limiting conditions for the evaluation.
  StepSpecification stepSpec_ = {0, 0, 0, 0, 0};  // don't evolve unless asked to.
  const uint64_t maxDestroyerEvents_;
  TerminationReason terminationReason_ = TerminationReason::NotTerminated;

  std::unordered_map<TokenID, AtomsVector> tokens_;
  TokenEventGraph causalGraph_;

  Atom nextAtom_ = 1;

  int64_t destroyedTokenCount_ = 0;

  // In another words, token counts by atom.
  // Note, we cannot use atomsIndex_, because it does not keep last generation tokens.
  std::unordered_map<Atom, int64_t> atomDegrees_;

  AtomsIndex atomsIndex_;

  HypergraphMatcher matcher_;

  std::vector<TokenID> unindexedTokens_;

  const bool deduplicatesTokens_;

  // Events by the hashes of their contexts, see TokenDeduplication. Only used if deduplicatesTokens_.
  std::unordered_map<uint64_t, std::vector<EventID>> contextHashesToEvents_;

  // All tokens that have an atom, unlike atomsIndex_, which does not have the tokens of the last generation. Only
  // used if deduplicatesTokens_.
  std::unordered_map<Atom, std::vector<TokenID>> atomsToTokens_;

  // Whether outputs can be tokens that events of the same generation created, see TokenDeduplication::Alternatives.
  // The members below are only used in that case.
  const bool deduplicatesAlternatives_;

  // Tokens created by the events of lastGeneration_, which can be the outputs of other events of that generation: by
  // all their atoms, and by each atom and its position. No event has them as inputs yet, because they are not matched
  // yet, see replaceOnce.
  Generation lastGeneration_ = 0;
  std::unordered_map<AtomsVector, std::vector<TokenID>, SequenceHash> lastGenerationTokensByAtoms_;
  std::unordered_map<std::pair<size_t, Atom>, std::vector<TokenID>, PositionAndAtomHash> lastGenerationTokensByAtom_;

  // Events that created an atom. There are several if new atoms of different events got the same name. The atoms of
  // the initial tokens are not here.
  std::unordered_map<Atom, std::vector<EventID>> atomsToCreatorEvents_;

  // Matches that are already events. Tokens are matched again if their atoms are renamed, which finds these matches
  // again.
  std::unordered_set<std::pair<RuleID, std::vector<TokenID>>, RuleAndTokensHash> eventMatches_;

  // Limits the time spent on an output. Tokens with all atoms the same are always found.
  static constexpr size_t maxAlternativeCandidates_ = 32;

  // Limits the time spent on an event, see earlierTokensForOutputs.
  static constexpr size_t maxEarlierStates_ = 16;

  // The same for the earlier states that are looked for separately for each creator of a token, for one event.
  static constexpr size_t maxEarlierStatesOfCreators_ = 64;

 public:
  Implementation(const std::vector<Rule>& rules,
                 const std::vector<AtomsVector>& initialTokens,
                 const uint64_t maxDestroyerEvents,
                 const HypergraphMatcher::OrderingSpec& orderingSpec,
                 const HypergraphMatcher::EventDeduplication& eventDeduplication,
                 const unsigned int randomSeed,
                 const TokenDeduplication tokenDeduplication)
      : Implementation(
            rules,
            initialTokens,
            maxDestroyerEvents,
            orderingSpec,
            eventDeduplication,
            randomSeed,
            tokenDeduplication,
            [this](const TokenID& tokenID) -> const AtomsVector& { return tokens_.at(tokenID); },
            [this](const TokenID& first, const TokenID& second) -> SeparationType {
              return causalGraph_.tokenSeparation(first, second);
            },
            [this](const std::vector<TokenID>& tokens) -> bool {
              return causalGraph_.hasUniqueHistory(tokens) || causalGraph_.canHappenTogether({}, tokens);
            }) {}

  int64_t replaceOnce(const std::function<bool()> shouldAbortOrTimeOut, bool resetStepSpec = false) {
    if (resetStepSpec) {
      updateStepSpec(StepSpecification{});
    }
    terminationReason_ = TerminationReason::NotTerminated;

    if (causalGraph_.eventsCount() >= static_cast<size_t>(stepSpec_.maxEvents)) {
      terminationReason_ = TerminationReason::MaxEvents;
      return 0;
    }

    if (deduplicatesAlternatives_) {
      // Tokens are only matched once the events of all earlier matches are made. Then events are made generation by
      // generation, and a token has all its creators and its final atoms when it is matched, so it is not matched
      // again after each of them.
      // This only chooses the next match.
      matcher_.removeMatchesInvolvingTokens({});
      deleteMatchesOfEvents();
      while (matcher_.empty() && !unindexedTokens_.empty()) {
        indexNewTokens(shouldAbortOrTimeOut);
        deleteMatchesOfEvents();
      }
    } else {
      indexNewTokens(shouldAbortOrTimeOut);
    }
    if (matcher_.empty()) {
      if (causalGraph_.largestGeneration() == stepSpec_.maxGenerationsLocal) {
        terminationReason_ = TerminationReason::MaxGenerationsLocal;
      } else {
        terminationReason_ = TerminationReason::Complete;
      }
      return 0;
    }
    const MatchPtr match = matcher_.nextMatch();

    const auto explicitRuleInputs = matcher_.matchInputAtomsVectors(match);
    const auto explicitRuleOutputs = matcher_.matchOutputAtomsVectors(match);

    // only makes sense to have final state step limits for a single history.
    if (!hasMultipleHistories()) {
      for (const auto function : {&Implementation::willExceedAtomLimits, &Implementation::willExceedTokenLimit}) {
        const auto willExceedAtomLimitsStatus = (this->*function)(explicitRuleInputs, explicitRuleOutputs);
        if (willExceedAtomLimitsStatus != TerminationReason::NotTerminated) {
          terminationReason_ = willExceedAtomLimitsStatus;
          return 0;
        }
      }
    }

    // At this point, we are committed to modifying the system.

    // The context is only defined if the smallest history that creates the inputs is unique.
    if (deduplicatesTokens_ && causalGraph_.hasUniqueHistory(match->inputTokens)) {
      const auto context = causalGraph_.contextTokens(match->inputTokens);
      const auto contextHash = hash(context);
      const auto existingOutputTokenIDs =
          existingTokensForOutputs(match->inputTokens, explicitRuleOutputs, context, contextHash);
      if (!existingOutputTokenIDs.empty()) {
        causalGraph_.addEventWithExistingOutputs(match->rule, match->inputTokens, existingOutputTokenIDs);
        contextHashesToEvents_[contextHash].push_back(static_cast<EventID>(causalGraph_.eventsCount()));
        if (deduplicatesAlternatives_) eventMatches_.insert({match->rule, match->inputTokens});
        matcher_.deleteMatch(match);
        return 1;
      }
      contextHashesToEvents_[contextHash].push_back(static_cast<EventID>(causalGraph_.eventsCount() + 1));
    }

    if (deduplicatesAlternatives_) {
      const auto earlierTokenIDs = earlierTokensForOutputs(match->inputTokens, explicitRuleOutputs);
      if (!earlierTokenIDs.empty()) {
        causalGraph_.addEventWithExistingOutputs(match->rule, match->inputTokens, earlierTokenIDs);
        eventMatches_.insert({match->rule, match->inputTokens});
        matcher_.deleteMatch(match);
        return 1;
      }
      replaceWithAlternativeOutputs(match, explicitRuleOutputs);
      return 1;
    }

    // Name newly created atoms as well, now all atoms in the output are explicitly named.
    const auto namedRuleOutputs = nameAnonymousAtoms(explicitRuleOutputs);

    const auto outputTokenIDs =
        causalGraph_.addEvent(match->rule, match->inputTokens, static_cast<int>(namedRuleOutputs.size()));

    addTokens(outputTokenIDs, namedRuleOutputs);

    if (maxDestroyerEvents_ == 1) {
      matcher_.removeMatchesInvolvingTokens(match->inputTokens);
      atomsIndex_.removeTokens(match->inputTokens);
      // The following only make sense for single-history systems.
      destroyedTokenCount_ += match->inputTokens.size();
      updateAtomDegrees(&atomDegrees_, match->inputTokens, -1);
    } else if (maxDestroyerEvents_ == static_cast<uint64_t>(std::numeric_limits<int64_t>::max())) {
      matcher_.deleteMatch(match);
    } else {
      // Only remove tokens whose destroyer events count reached the maximum.
      matcher_.deleteMatch(match);
      std::vector<TokenID> inputTokensToRemove;
      for (const auto& id : match->inputTokens) {
        if (causalGraph_.destroyerEventsCount(id) >= maxDestroyerEvents_) {
          inputTokensToRemove.push_back(id);
        }
      }
      matcher_.removeMatchesInvolvingTokens(inputTokensToRemove);
      atomsIndex_.removeTokens(inputTokensToRemove);
    }

    return 1;
  }

  int64_t replace(const StepSpecification stepSpec,
                  const std::function<bool()>& shouldAbort,
                  std::chrono::steady_clock::duration const timeConstraint) {
    updateStepSpec(stepSpec);
    int64_t count = 0;
    if (maxDestroyerEvents_ == 0) {
      return count;
    }

    auto startTime = std::chrono::steady_clock::now();
    const std::function<bool()> shouldTimeOut = [startTime, timeConstraint]() {
      return (std::chrono::steady_clock::now() - startTime) > timeConstraint;
    };

    const std::function<bool()> shouldAbortOrTimeOut = [this, &shouldAbort, &shouldTimeOut]() {
      if (shouldAbort()) {
        terminationReason_ = TerminationReason::Aborted;
        return true;
      }
      if (shouldTimeOut()) {
        terminationReason_ = TerminationReason::TimeConstrained;
        return true;
      }

      return false;
    };

    while (true) {
      if (replaceOnce(shouldAbortOrTimeOut)) {
        ++count;
      } else {
        return count;
      }
    }
  }

  std::vector<AtomsVector> tokens() const {
    std::vector<std::pair<TokenID, AtomsVector>> idsAndTokens(tokens_.begin(), tokens_.end());
    std::sort(idsAndTokens.begin(), idsAndTokens.end(), [](const auto& a, const auto& b) { return a.first < b.first; });
    std::vector<AtomsVector> result;
    result.reserve(idsAndTokens.size());
    for (const auto& idAndToken : idsAndTokens) {
      result.emplace_back(idAndToken.second);
    }
    return result;
  }

  Generation maxCompleteGeneration(const std::function<bool()>& shouldAbort) {
    indexNewTokens(shouldAbort);
    auto matches = matcher_.allMatches();
    if (deduplicatesAlternatives_) {
      matches.erase(std::remove_if(matches.begin(),
                                   matches.end(),
                                   [this](const MatchPtr& match) {
                                     return eventMatches_.count({match->rule, match->inputTokens});
                                   }),
                    matches.end());
    }
    return std::min(smallestGeneration(matches), causalGraph_.largestGeneration());
  }

  TerminationReason terminationReason() const { return terminationReason_; }

  const std::vector<Event>& events() const { return causalGraph_.events(); }

 private:
  Implementation(const std::vector<Rule>& rules,
                 const std::vector<AtomsVector>& initialTokens,
                 const uint64_t maxDestroyerEvents,
                 const HypergraphMatcher::OrderingSpec& orderingSpec,
                 const HypergraphMatcher::EventDeduplication& eventDeduplication,
                 const unsigned int randomSeed,
                 const TokenDeduplication tokenDeduplication,
                 const GetAtomsVectorFunc& getAtomsVector,
                 const GetTokenSeparationFunc& getTokenSeparation,
                 const GetTokensExistTogetherFunc& getTokensExistTogether)
      : rules_(optimizeRules(rules, maxDestroyerEvents)),
        maxDestroyerEvents_(maxDestroyerEvents),
        causalGraph_(static_cast<int>(initialTokens.size()), separationTrackingMethod(maxDestroyerEvents, rules)),
        atomsIndex_(getAtomsVector),
        matcher_(rules_,
                 &atomsIndex_,
                 getAtomsVector,
                 getTokenSeparation,
                 orderingSpec,
                 eventDeduplication,
                 randomSeed,
                 getTokensExistTogether),
        deduplicatesTokens_(tokenDeduplication != TokenDeduplication::None &&
                            maxDestroyerEvents == static_cast<uint64_t>(std::numeric_limits<int64_t>::max()) &&
                            std::all_of(rules.begin(),
                                        rules.end(),
                                        [](const Rule& rule) {
                                          return rule.eventSelectionFunction == EventSelectionFunction::Spacelike;
                                        })),
        deduplicatesAlternatives_(deduplicatesTokens_ && tokenDeduplication == TokenDeduplication::Alternatives) {
    for (const auto& token : initialTokens) {
      for (const auto& atom : token) {
        if (atom <= 0) throw Error::NonPositiveAtoms;
        nextAtom_ = std::max(nextAtom_ - 1, atom);
        incrementNextAtom();
      }
    }
    addTokens(causalGraph_.allTokenIDs(), initialTokens);
  }

  std::vector<Rule> optimizeRules(const std::vector<Rule>& rules, uint64_t maxDestroyerEvents) {
    if (maxDestroyerEvents == 1) {
      // The real optimization happens later when we call separationTrackingMethod(1, rules) by setting
      // SeparationTrackingMethod to None.
      // EventSelectionFunction is set to All in each rule to prevent breaking: SeparationTrackingMethod::None causes
      // isSpacelikeSeparated(...) to be always false for any token pair, thus no new event whose rule is only
      // applied when tokens are spacelike separated would occur.
      std::vector<Rule> newRules;
      newRules.reserve(rules.size());
      for (const auto& rule : rules) {
        newRules.push_back(Rule{rule.inputs, rule.outputs, EventSelectionFunction::All});
      }
      return newRules;
    } else {
      return rules;
    }
  }

  Atom incrementNextAtom() {
    if (nextAtom_ == std::numeric_limits<Atom>::max()) {
      throw Error::AtomCountOverflow;
    }
    return ++nextAtom_;
  }

  void updateStepSpec(const StepSpecification newStepSpec) {
    throwIfInvalidStepSpec(newStepSpec);
    const auto previousMaxGeneration = stepSpec_.maxGenerationsLocal;
    stepSpec_ = newStepSpec;
    if (newStepSpec.maxGenerationsLocal > previousMaxGeneration) {
      for (const auto& idAndToken : tokens_) {
        if (causalGraph_.tokenGeneration(idAndToken.first) == previousMaxGeneration) {
          unindexedTokens_.push_back(idAndToken.first);
        }
      }
    }
  }

  void throwIfInvalidStepSpec(const StepSpecification& stepSpec) const {
    if (hasMultipleHistories()) {
      // cannot support final state step limiters for a multihistory.
      const std::vector<int64_t> finalStateStepLimits = {
          stepSpec.maxFinalAtoms, stepSpec.maxFinalAtomDegree, stepSpec.maxFinalTokens};
      for (const auto stepLimit : finalStateStepLimits) {
        if (stepLimit != stepLimitDisabled) throw Error::FinalStateStepSpecificationForMultihistory;
      }
    }
  }

  void indexNewTokens(const std::function<bool()>& shouldAbort) {
    if (deduplicatesAlternatives_) {
      // Tokens whose atoms were renamed are matched again, and they can be here more than once.
      std::sort(unindexedTokens_.begin(), unindexedTokens_.end());
      unindexedTokens_.erase(std::unique(unindexedTokens_.begin(), unindexedTokens_.end()), unindexedTokens_.end());
      // Matched tokens can be inputs of events, and then they should not get another creator.
      lastGenerationTokensByAtoms_.clear();
      lastGenerationTokensByAtom_.clear();
    }
    // Atoms index must be updated first, because the matcher uses it to discover tokens.
    atomsIndex_.addTokens(unindexedTokens_);
    matcher_.addMatchesInvolvingTokens(unindexedTokens_, shouldAbort);
    unindexedTokens_.clear();
  }

  bool hasMultipleHistories() const { return maxDestroyerEvents_ > 1; }

  TerminationReason willExceedAtomLimits(const std::vector<AtomsVector>& explicitRuleInputs,
                                         const std::vector<AtomsVector>& explicitRuleOutputs) const {
    if (stepSpec_.maxFinalAtoms == stepLimitDisabled && stepSpec_.maxFinalAtomDegree == stepLimitDisabled) {
      return TerminationReason::NotTerminated;
    }

    const int64_t currentAtomsCount = static_cast<int64_t>(atomDegrees_.size());

    std::unordered_map<Atom, int64_t> atomDegreeDeltas;
    updateAtomDegrees(&atomDegreeDeltas, explicitRuleInputs, -1, false);
    updateAtomDegrees(&atomDegreeDeltas, explicitRuleOutputs, +1, false);

    int64_t newAtomsCount = currentAtomsCount;
    for (const auto& atomAndDegreeDelta : atomDegreeDeltas) {
      const Atom atom = atomAndDegreeDelta.first;
      const int64_t degreeDelta = atomAndDegreeDelta.second;
      const int64_t currentDegree = static_cast<int64_t>(atomDegrees_.count(atom)) ? atomDegrees_.at(atom) : 0;
      if (currentDegree == 0 && degreeDelta > 0) {
        ++newAtomsCount;
      } else if (currentDegree > 0 && currentDegree + degreeDelta == 0) {
        --newAtomsCount;
      }

      // Check atom degree.
      if (currentDegree + degreeDelta > stepSpec_.maxFinalAtomDegree) {
        return TerminationReason::MaxFinalAtomDegree;
      }
    }

    if (newAtomsCount > stepSpec_.maxFinalAtoms) {
      return TerminationReason::MaxFinalAtoms;
    } else {
      return TerminationReason::NotTerminated;
    }
  }

  static void updateAtomDegrees(std::unordered_map<Atom, int64_t>* atomDegrees,
                                const std::vector<AtomsVector>& deltaTokens,
                                const int64_t deltaCount,
                                bool deleteIfZero = true) {
    for (const auto& token : deltaTokens) {
      const std::unordered_set<Atom> tokenAtoms(token.begin(), token.end());
      for (const auto& atom : tokenAtoms) {
        (*atomDegrees)[atom] += deltaCount;
        if (deleteIfZero && (*atomDegrees)[atom] == 0) {
          atomDegrees->erase(atom);
        }
      }
    }
  }

  TerminationReason willExceedTokenLimit(const std::vector<AtomsVector>& explicitRuleInputs,
                                         const std::vector<AtomsVector>& explicitRuleOutputs) const {
    if (stepSpec_.maxFinalTokens == stepLimitDisabled) {
      return TerminationReason::NotTerminated;
    }

    const int64_t currentTokenCount = causalGraph_.tokenCount() - destroyedTokenCount_;
    const int64_t newTokenCount = currentTokenCount - static_cast<int64_t>(explicitRuleInputs.size()) +
                                  static_cast<int64_t>(explicitRuleOutputs.size());
    if (newTokenCount > stepSpec_.maxFinalTokens) {
      return TerminationReason::MaxFinalTokens;
    } else {
      return TerminationReason::NotTerminated;
    }
  }

  // The order of tokens does not change the hash.
  static uint64_t hash(const std::vector<TokenID>& tokens) {
    uint64_t result = tokens.size();
    for (const auto& token : tokens) {
      result += mix(static_cast<uint64_t>(token));
    }
    return result;
  }

  // The matcher finds the matches of the events again if their tokens are matched again.
  void deleteMatchesOfEvents() {
    if (!deduplicatesAlternatives_) return;
    while (!matcher_.empty()) {
      const MatchPtr match = matcher_.nextMatch();
      if (!eventMatches_.count({match->rule, match->inputTokens})) return;
      matcher_.deleteMatch(match);
      // Only chooses the next match.
      matcher_.removeMatchesInvolvingTokens({});
    }
  }

  // Makes the event of the match. Its outputs are existing tokens where possible, see
  // TokenDeduplication::Alternatives, and new tokens otherwise.
  void replaceWithAlternativeOutputs(const MatchPtr& match, const std::vector<AtomsVector>& explicitRuleOutputs) {
    // The event is added before its outputs are known, because which tokens can be its outputs depends on which
    // events are never in one history with it.
    causalGraph_.addEvent(match->rule, match->inputTokens, 0);
    const EventID eventID = static_cast<EventID>(causalGraph_.eventsCount());
    Generation generation = 0;
    for (const auto& token : match->inputTokens) {
      generation = std::max(generation, causalGraph_.tokenGeneration(token) + 1);
    }
    if (generation != lastGeneration_) {
      lastGenerationTokensByAtoms_.clear();
      lastGenerationTokensByAtom_.clear();
      lastGeneration_ = generation;
    }

    auto outputs = explicitRuleOutputs;
    std::vector<TokenID> outputTokens(outputs.size(), -1);
    // Whether an event is never in one history with the new event.
    std::unordered_map<EventID, bool> isAlternativeEvent;
    for (size_t outputIndex = 0; outputIndex < outputs.size(); ++outputIndex) {
      for (const auto& candidate : alternativeCandidates(outputs[outputIndex])) {
        if (std::find(outputTokens.begin(), outputTokens.end(), candidate) != outputTokens.end()) continue;
        std::unordered_map<Atom, Atom> names;
        if (!namesForAlternative(outputs[outputIndex], candidate, eventID, &isAlternativeEvent, &names)) continue;
        outputTokens[outputIndex] = candidate;
        for (const auto& atomAndName : names) {
          const auto& atom = atomAndName.first;
          const auto& name = atomAndName.second;
          if (atom == name) continue;
          if (atom < 0) {
            atomsToCreatorEvents_[name].push_back(eventID);
          } else {
            renameAtom(atom, name);
          }
          for (auto& output : outputs) {
            std::replace(output.begin(), output.end(), atom, name);
          }
        }
        break;
      }
    }

    const auto namedOutputs = nameAnonymousAtoms(outputs);
    for (size_t outputIndex = 0; outputIndex < outputs.size(); ++outputIndex) {
      for (size_t atomIndex = 0; atomIndex < outputs[outputIndex].size(); ++atomIndex) {
        if (outputs[outputIndex][atomIndex] < 0) {
          atomsToCreatorEvents_[namedOutputs[outputIndex][atomIndex]] = {eventID};
        }
      }
    }

    const auto outputTokenIDs = causalGraph_.setLastEventAlternativeOutputs(outputTokens);
    std::vector<TokenID> newTokenIDs;
    std::vector<AtomsVector> newTokens;
    for (size_t outputIndex = 0; outputIndex < outputs.size(); ++outputIndex) {
      // The existing tokens are not matched yet, so they are matched with all their creators.
      if (outputTokens[outputIndex] < 0) {
        newTokenIDs.push_back(outputTokenIDs[outputIndex]);
        newTokens.push_back(namedOutputs[outputIndex]);
      }
    }
    addTokens(newTokenIDs, newTokens);
    for (const auto& token : newTokenIDs) {
      addLastGenerationToken(token);
    }

    eventMatches_.insert({match->rule, match->inputTokens});
    matcher_.deleteMatch(match);
  }

  // Tokens that can be tried as an output with these atoms: the tokens with exactly these atoms first, then the
  // tokens with at least one of its atoms at the same position, for which other atoms would be renamed.
  std::vector<TokenID> alternativeCandidates(const AtomsVector& output) const {
    std::vector<TokenID> result;
    const auto sameAtomsIterator = lastGenerationTokensByAtoms_.find(output);
    if (sameAtomsIterator != lastGenerationTokensByAtoms_.end()) result = sameAtomsIterator->second;
    const size_t sameAtomsCount = result.size();
    for (size_t position = 0; position < output.size(); ++position) {
      if (output[position] < 0) continue;
      const auto tokensIterator = lastGenerationTokensByAtom_.find({position, output[position]});
      if (tokensIterator == lastGenerationTokensByAtom_.end()) continue;
      for (const auto& token : tokensIterator->second) {
        if (result.size() >= sameAtomsCount + maxAlternativeCandidates_) return result;
        if (std::find(result.begin(), result.end(), token) == result.end()) result.push_back(token);
      }
    }
    return result;
  }

  // The atoms of the candidate token for the atoms of the output if the candidate can be that output, see
  // TokenDeduplication::Alternatives. New atoms of the output are negative.
  bool namesForAlternative(const AtomsVector& output,
                           const TokenID candidateToken,
                           const EventID newEvent,
                           std::unordered_map<EventID, bool>* isAlternativeEvent,
                           std::unordered_map<Atom, Atom>* names) const {
    const auto& candidate = tokens_.at(candidateToken);
    if (candidate.size() != output.size()) return false;

    // Different atoms should stay different.
    std::unordered_set<Atom> usedNames;
    for (size_t position = 0; position < output.size(); ++position) {
      const auto insertion = names->insert({output[position], candidate[position]});
      if (insertion.second) {
        if (!usedNames.insert(candidate[position]).second) return false;
      } else if (insertion.first->second != candidate[position]) {
        return false;
      }
    }
    for (const auto& atomAndName : *names) {
      if (atomAndName.first != atomAndName.second && names->count(atomAndName.second)) return false;
    }

    // What is known without asking about events, which can take a search.
    for (const auto& atomAndName : *names) {
      const auto& atom = atomAndName.first;
      const auto& name = atomAndName.second;
      if (atom == name) continue;
      const auto nameCreatorsIterator = atomsToCreatorEvents_.find(name);
      if (nameCreatorsIterator == atomsToCreatorEvents_.end()) return false;
      if (atom < 0) continue;
      const auto atomCreatorsIterator = atomsToCreatorEvents_.find(atom);
      if (atomCreatorsIterator == atomsToCreatorEvents_.end()) return false;
      const auto& atomCreators = atomCreatorsIterator->second;
      const auto& nameCreators = nameCreatorsIterator->second;
      // The new event is in one history with itself.
      if (std::find(atomCreators.begin(), atomCreators.end(), newEvent) != atomCreators.end() ||
          std::find(nameCreators.begin(), nameCreators.end(), newEvent) != nameCreators.end()) {
        return false;
      }
    }

    const auto isAlternative = [this, &newEvent, isAlternativeEvent](const EventID event) {
      // The new event is a creator of the atoms that it already gave to its other outputs.
      if (event == newEvent) return false;
      const auto knownIterator = isAlternativeEvent->find(event);
      if (knownIterator != isAlternativeEvent->end()) return knownIterator->second;
      const bool result = !causalGraph_.canHappenTogether({event, newEvent}, {});
      (*isAlternativeEvent)[event] = result;
      return result;
    };

    for (const auto& creator : causalGraph_.creatorEvents(candidateToken)) {
      if (!isAlternative(creator)) return false;
    }

    // Atoms that become the same should never exist at the same time.
    for (const auto& atomAndName : *names) {
      const auto& atom = atomAndName.first;
      const auto& name = atomAndName.second;
      if (atom == name) continue;
      const auto& nameCreators = atomsToCreatorEvents_.at(name);
      if (atom < 0) {
        for (const auto& nameCreator : nameCreators) {
          if (!isAlternative(nameCreator)) return false;
        }
      } else {
        for (const auto& atomCreator : atomsToCreatorEvents_.at(atom)) {
          for (const auto& nameCreator : nameCreators) {
            if (causalGraph_.canHappenTogether({atomCreator, nameCreator}, {})) return false;
          }
        }
      }
    }
    return true;
  }

  // Replaces the atom with the name in all tokens. The tokens are matched again, because they can have new matches
  // with the tokens that have the name.
  void renameAtom(const Atom atom, const Atom name) {
    const std::vector<TokenID> tokensToRename = atomsToTokens_.at(atom);
    // Should be done before the atoms change, because the index gets the atoms from tokens_.
    atomsIndex_.removeTokens(tokensToRename);
    for (const auto& token : tokensToRename) {
      const bool isLastGenerationToken = lastGeneration_ > 0 && causalGraph_.tokenGeneration(token) == lastGeneration_;
      if (isLastGenerationToken) removeLastGenerationToken(token);
      auto& atoms = tokens_.at(token);
      std::replace(atoms.begin(), atoms.end(), atom, name);
      if (isLastGenerationToken) addLastGenerationToken(token);
      atomsToTokens_[name].push_back(token);
      if (causalGraph_.tokenGeneration(token) < stepSpec_.maxGenerationsLocal) unindexedTokens_.push_back(token);
    }
    atomsToTokens_.erase(atom);

    const std::vector<EventID> atomCreators = atomsToCreatorEvents_.at(atom);
    auto& nameCreators = atomsToCreatorEvents_[name];
    nameCreators.insert(nameCreators.end(), atomCreators.begin(), atomCreators.end());
    atomsToCreatorEvents_.erase(atom);
  }

  void addLastGenerationToken(const TokenID token) {
    const auto& atoms = tokens_.at(token);
    lastGenerationTokensByAtoms_[atoms].push_back(token);
    for (size_t position = 0; position < atoms.size(); ++position) {
      lastGenerationTokensByAtom_[{position, atoms[position]}].push_back(token);
    }
  }

  void removeLastGenerationToken(const TokenID token) {
    const auto& atoms = tokens_.at(token);
    const auto erase = [&token](std::vector<TokenID>* tokens) {
      tokens->erase(std::remove(tokens->begin(), tokens->end(), token), tokens->end());
    };
    erase(&lastGenerationTokensByAtoms_[atoms]);
    for (size_t position = 0; position < atoms.size(); ++position) {
      erase(&lastGenerationTokensByAtom_[{position, atoms[position]}]);
    }
  }

  // Tokens that can be the outputs of an event instead of new ones, see TokenDeduplication. The tokens are in the
  // order of the outputs. Empty if there are none.
  std::vector<TokenID> existingTokensForOutputs(const std::vector<TokenID>& inputTokens,
                                                const std::vector<AtomsVector>& outputs,
                                                const std::vector<TokenID>& context,
                                                const uint64_t contextHash) const {
    if (outputs.empty()) return {};
    const auto isAtomInContext = [this, &context](const Atom atom) { return isAtomInTokens(atom, context); };

    // The event returns the state to what it was before it.
    auto result = tokensForOutputs(inputTokens, outputs, isAtomInContext);
    if (!result.empty()) return result;

    const auto contextEventsIterator = contextHashesToEvents_.find(contextHash);
    if (contextEventsIterator == contextHashesToEvents_.end()) return {};
    for (const auto& eventID : contextEventsIterator->second) {
      const auto& event = causalGraph_.events()[eventID];
      for (const auto* candidateTokens : {&event.outputTokens, &event.inputTokens}) {
        result = tokensForOutputs(*candidateTokens, outputs, isAtomInContext);
        // Different contexts can have the same hash.
        if (!result.empty() && causalGraph_.contextTokens(event.inputTokens) == context) return result;
      }
    }
    return {};
  }

  // Tokens of an earlier state that the outputs are, in the order of the outputs, see
  // TokenDeduplication::Alternatives. Unlike existingTokensForOutputs, does not need the smallest history of the
  // inputs to be unique: the earlier states are found by going back from the inputs event by event. Empty if there
  // are none.
  std::vector<TokenID> earlierTokensForOutputs(const std::vector<TokenID>& inputTokens,
                                               const std::vector<AtomsVector>& outputs) const {
    if (outputs.empty()) return {};

    // Whether a token with the atom can exist next to the inputs, that is, is in one of their contexts.
    std::unordered_map<Atom, bool> isAtomInContexts;
    const auto isAtomInContext = [this, &inputTokens, &isAtomInContexts](const Atom atom) {
      const auto knownIterator = isAtomInContexts.find(atom);
      if (knownIterator != isAtomInContexts.end()) return knownIterator->second;
      bool result = false;
      const auto atomTokensIterator = atomsToTokens_.find(atom);
      if (atomTokensIterator != atomsToTokens_.end()) {
        auto tokens = inputTokens;
        tokens.push_back(-1);
        for (const auto& token : atomTokensIterator->second) {
          if (std::find(inputTokens.begin(), inputTokens.end(), token) != inputTokens.end()) continue;
          tokens.back() = token;
          if (causalGraph_.canHappenTogether({}, tokens)) {
            result = true;
            break;
          }
        }
      }
      isAtomInContexts[atom] = result;
      return result;
    };

    // The tokens that exist instead of the inputs before the last events of their histories, breadth first.
    std::vector<std::vector<TokenID>> states = {inputTokens};
    std::sort(states.front().begin(), states.front().end());
    size_t creatorStatesLeft = maxEarlierStatesOfCreators_;
    for (size_t stateIndex = 0; stateIndex < states.size(); ++stateIndex) {
      // The state is not a reference, because states is changed below.
      const auto state = states[stateIndex];
      const auto result = tokensForOutputs(state, outputs, isAtomInContext);
      if (!result.empty()) return result;
      addStatesBefore(state, &creatorStatesLeft, &states);
    }
    return {};
  }

  // Adds the states that exist instead of the state before the last event of every history after which the state
  // exists, while there are fewer than maxEarlierStates_ of them. sortedState should be sorted.
  void addStatesBefore(const std::vector<TokenID>& sortedState,
                       size_t* creatorStatesLeft,
                       std::vector<std::vector<TokenID>>* states) const {
    const auto addState = [&states](std::vector<TokenID> state) {
      if (std::find(states->begin(), states->end(), state) == states->end()) states->push_back(std::move(state));
    };

    // The events that all these histories have.
    for (const auto& eventID : causalGraph_.lastEventsBefore(sortedState)) {
      if (states->size() >= maxEarlierStates_) return;
      addState(stateBefore(sortedState, eventID));
    }

    // Every history has one of the creators of a token that has several. What was there before each of the creators
    // can be different, but a state that is earlier whichever creator it is, is earlier in every history.
    for (const auto& token : sortedState) {
      if (states->size() >= maxEarlierStates_) return;
      const auto creators = causalGraph_.creatorEvents(token);
      if (creators.size() < 2) continue;
      std::vector<std::vector<TokenID>> commonStates;
      bool isFirstCreator = true;
      for (const auto& creator : creators) {
        // A token exists after every one of its creators, so there is nothing to ask if it is the whole state.
        if (sortedState.size() > 1 && !causalGraph_.canHappenTogether({creator}, sortedState)) continue;
        const auto& creatorOutputs = causalGraph_.events()[creator].outputTokens;
        std::vector<std::vector<TokenID>> creatorStates;
        // The creator is the last event of the history only if nothing has destroyed its outputs.
        if (std::all_of(creatorOutputs.begin(), creatorOutputs.end(), [&sortedState](const TokenID& output) {
              return std::binary_search(sortedState.begin(), sortedState.end(), output);
            })) {
          creatorStates = earlierStates(stateBefore(sortedState, creator), creatorStatesLeft);
        }
        if (isFirstCreator) {
          commonStates = std::move(creatorStates);
          isFirstCreator = false;
        } else {
          commonStates.erase(std::remove_if(commonStates.begin(),
                                            commonStates.end(),
                                            [&creatorStates](const std::vector<TokenID>& state) {
                                              return std::find(creatorStates.begin(), creatorStates.end(), state) ==
                                                     creatorStates.end();
                                            }),
                             commonStates.end());
        }
        if (commonStates.empty()) break;
      }
      for (auto& state : commonStates) {
        if (states->size() >= maxEarlierStates_) return;
        addState(std::move(state));
      }
    }
  }

  // The state and the states that exist instead of it earlier in every history after which it exists, breadth first.
  // Stops looking for more of them once creatorStatesLeft states are looked at, in all calls for one event.
  std::vector<std::vector<TokenID>> earlierStates(const std::vector<TokenID>& sortedState,
                                                  size_t* creatorStatesLeft) const {
    std::vector<std::vector<TokenID>> states = {sortedState};
    for (size_t stateIndex = 0; stateIndex < states.size() && *creatorStatesLeft > 0; ++stateIndex) {
      --*creatorStatesLeft;
      // The state is not a reference, because states is changed below.
      const auto state = states[stateIndex];
      addStatesBefore(state, creatorStatesLeft, &states);
    }
    return states;
  }

  // The tokens that exist instead of the state before the event, which has all its outputs in the state. Sorted.
  std::vector<TokenID> stateBefore(const std::vector<TokenID>& state, const EventID eventID) const {
    const auto& event = causalGraph_.events()[eventID];
    std::vector<TokenID> result = event.inputTokens;
    for (const auto& token : state) {
      if (std::find(event.outputTokens.begin(), event.outputTokens.end(), token) == event.outputTokens.end()) {
        result.push_back(token);
      }
    }
    std::sort(result.begin(), result.end());
    return result;
  }

  // The candidates in the order in which they are the outputs with their new atoms (the negative ones) named as
  // different atoms that are not in the context. Empty if there is no such order.
  std::vector<TokenID> tokensForOutputs(const std::vector<TokenID>& candidateTokens,
                                        const std::vector<AtomsVector>& outputs,
                                        const std::function<bool(Atom)>& isAtomInContext) const {
    if (candidateTokens.size() != outputs.size()) return {};
    std::unordered_set<Atom> namedAtoms;
    for (const auto& output : outputs) {
      for (const auto& atom : output) {
        if (atom > 0) namedAtoms.insert(atom);
      }
    }
    std::vector<TokenID> result(outputs.size(), -1);
    std::unordered_map<Atom, Atom> names;
    if (nameOutputs(0, candidateTokens, outputs, isAtomInContext, &namedAtoms, &names, &result)) {
      return result;
    } else {
      return {};
    }
  }

  bool nameOutputs(const size_t outputIndex,
                   const std::vector<TokenID>& candidateTokens,
                   const std::vector<AtomsVector>& outputs,
                   const std::function<bool(Atom)>& isAtomInContext,
                   std::unordered_set<Atom>* namedAtoms,
                   std::unordered_map<Atom, Atom>* names,
                   std::vector<TokenID>* result) const {
    if (outputIndex == outputs.size()) return true;
    const auto& output = outputs[outputIndex];
    for (const auto& candidateToken : candidateTokens) {
      if (std::find(result->begin(), result->begin() + outputIndex, candidateToken) != result->begin() + outputIndex) {
        continue;
      }
      const auto& candidate = tokens_.at(candidateToken);
      if (candidate.size() != output.size()) continue;

      std::vector<Atom> newlyNamedAtoms;
      bool isSame = true;
      for (size_t i = 0; i < output.size() && isSame; ++i) {
        if (output[i] > 0) {
          isSame = candidate[i] == output[i];
        } else if (names->count(output[i])) {
          isSame = candidate[i] == names->at(output[i]);
        } else if (namedAtoms->count(candidate[i]) || isAtomInContext(candidate[i])) {
          isSame = false;
        } else {
          (*names)[output[i]] = candidate[i];
          namedAtoms->insert(candidate[i]);
          newlyNamedAtoms.push_back(output[i]);
        }
      }

      if (isSame) {
        (*result)[outputIndex] = candidateToken;
        if (nameOutputs(outputIndex + 1, candidateTokens, outputs, isAtomInContext, namedAtoms, names, result)) {
          return true;
        }
      }
      for (const auto& atom : newlyNamedAtoms) {
        namedAtoms->erase(names->at(atom));
        names->erase(atom);
      }
    }
    return false;
  }

  // sortedTokens should be sorted.
  bool isAtomInTokens(const Atom atom, const std::vector<TokenID>& sortedTokens) const {
    const auto atomTokensIterator = atomsToTokens_.find(atom);
    if (atomTokensIterator == atomsToTokens_.end()) return false;
    for (const auto& token : atomTokensIterator->second) {
      if (std::binary_search(sortedTokens.begin(), sortedTokens.end(), token)) return true;
    }
    return false;
  }

  std::vector<AtomsVector> nameAnonymousAtoms(const std::vector<AtomsVector>& atomVectors) {
    std::unordered_map<Atom, Atom> names;
    std::vector<AtomsVector> result = atomVectors;
    for (auto& token : result) {
      for (auto& atom : token) {
        if (atom < 0 && names.count(atom) == 0) {
          names[atom] = incrementNextAtom();
        }
        if (atom < 0) {
          atom = names[atom];
        }
      }
    }

    return result;
  }

  void addTokens(const std::vector<TokenID>& ids, const std::vector<AtomsVector>& tokens) {
    if (ids.empty()) return;

    for (size_t index = 0; index < ids.size(); ++index) {
      tokens_.insert(std::make_pair(ids[index], tokens[index]));

      // If generation is at least maxGeneration_, we will never use these tokens as inputs, so no need adding them
      // to the index.
      if (causalGraph_.tokenGeneration(ids[index]) < stepSpec_.maxGenerationsLocal) {
        unindexedTokens_.push_back(ids[index]);
      }

      if (deduplicatesTokens_) {
        for (const auto& atom : std::unordered_set<Atom>(tokens[index].begin(), tokens[index].end())) {
          atomsToTokens_[atom].push_back(ids[index]);
        }
      }
    }

    // atom degrees are only used for final state step limiters
    if (!hasMultipleHistories()) updateAtomDegrees(&atomDegrees_, tokens, +1);
  }

  void updateAtomDegrees(std::unordered_map<Atom, int64_t>* atomDegrees,
                         const std::vector<TokenID>& deltaTokenIDs,
                         const int64_t deltaCount) const {
    std::vector<AtomsVector> tokens;
    tokens.reserve(deltaTokenIDs.size());
    for (const auto id : deltaTokenIDs) {
      tokens.emplace_back(tokens_.at(id));
    }
    updateAtomDegrees(atomDegrees, tokens, deltaCount);
  }

  Generation smallestGeneration(const std::vector<MatchPtr>& matches) const {
    Generation smallestSoFar = std::numeric_limits<Generation>::max();
    for (const auto& match : matches) {
      Generation largestForTheMatch = 0;
      for (const TokenID id : match->inputTokens) {
        largestForTheMatch = std::max(largestForTheMatch, causalGraph_.tokenGeneration(id));
      }
      smallestSoFar = std::min(smallestSoFar, largestForTheMatch);
    }
    return smallestSoFar;
  }

  static TokenEventGraph::SeparationTrackingMethod separationTrackingMethod(const uint64_t maxDestroyerEvents,
                                                                            const std::vector<Rule>& rules) {
    if (maxDestroyerEvents == 1) {
      // No need of tracking the separation between tokens if these are removed after each destroyer event.
      return TokenEventGraph::SeparationTrackingMethod::None;
    }
    for (const auto& rule : rules) {
      if (rule.eventSelectionFunction != EventSelectionFunction::All) {
        return TokenEventGraph::SeparationTrackingMethod::DestroyerChoices;
      }
    }
    return TokenEventGraph::SeparationTrackingMethod::None;
  }
};

HypergraphSubstitutionSystem::HypergraphSubstitutionSystem(
    const std::vector<Rule>& rules,
    const std::vector<AtomsVector>& initialTokens,
    uint64_t maxDestroyerEvents,
    const HypergraphMatcher::OrderingSpec& orderingSpec,
    const HypergraphMatcher::EventDeduplication& eventDeduplication,
    unsigned int randomSeed,
    TokenDeduplication tokenDeduplication)
    : implementation_(std::make_shared<Implementation>(
          rules, initialTokens, maxDestroyerEvents, orderingSpec, eventDeduplication, randomSeed, tokenDeduplication)) {
}

int64_t HypergraphSubstitutionSystem::replaceOnce(const std::function<bool()>& shouldAbort) {
  return implementation_->replaceOnce(shouldAbort, true);
}

int64_t HypergraphSubstitutionSystem::replace(const StepSpecification& stepSpec,
                                              const std::function<bool()>& shouldAbort,
                                              std::chrono::steady_clock::duration const timeConstraint) {
  return implementation_->replace(stepSpec, shouldAbort, timeConstraint);
}

std::vector<AtomsVector> HypergraphSubstitutionSystem::tokens() const { return implementation_->tokens(); }

Generation HypergraphSubstitutionSystem::maxCompleteGeneration(const std::function<bool()>& shouldAbort) {
  return implementation_->maxCompleteGeneration(shouldAbort);
}

HypergraphSubstitutionSystem::TerminationReason HypergraphSubstitutionSystem::terminationReason() const {
  return implementation_->terminationReason();
}

const std::vector<Event>& HypergraphSubstitutionSystem::events() const { return implementation_->events(); }
}  // namespace SetReplace
