#include "HypergraphSubstitutionSystem.hpp"

#include <algorithm>
#include <limits>
#include <memory>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace SetReplace {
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

    indexNewTokens(shouldAbortOrTimeOut);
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

    if (deduplicatesTokens_) {
      const auto context = causalGraph_.contextTokens(match->inputTokens);
      const auto contextHash = hash(context);
      const auto existingOutputTokenIDs =
          existingTokensForOutputs(match->inputTokens, explicitRuleOutputs, context, contextHash);
      if (!existingOutputTokenIDs.empty()) {
        causalGraph_.addEventWithExistingOutputs(match->rule, match->inputTokens, existingOutputTokenIDs);
        contextHashesToEvents_[contextHash].push_back(static_cast<EventID>(causalGraph_.eventsCount()));
        matcher_.deleteMatch(match);
        return 1;
      }
      contextHashesToEvents_[contextHash].push_back(static_cast<EventID>(causalGraph_.eventsCount() + 1));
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
    return std::min(smallestGeneration(matcher_.allMatches()), causalGraph_.largestGeneration());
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
                 const GetTokenSeparationFunc& getTokenSeparation)
      : rules_(optimizeRules(rules, maxDestroyerEvents)),
        maxDestroyerEvents_(maxDestroyerEvents),
        causalGraph_(static_cast<int>(initialTokens.size()), separationTrackingMethod(maxDestroyerEvents, rules)),
        atomsIndex_(getAtomsVector),
        matcher_(
            rules_, &atomsIndex_, getAtomsVector, getTokenSeparation, orderingSpec, eventDeduplication, randomSeed),
        deduplicatesTokens_(tokenDeduplication == TokenDeduplication::SameContext &&
                            maxDestroyerEvents == static_cast<uint64_t>(std::numeric_limits<int64_t>::max()) &&
                            std::all_of(rules.begin(), rules.end(), [](const Rule& rule) {
                              return rule.eventSelectionFunction == EventSelectionFunction::Spacelike;
                            })) {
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
      // splitmix64
      uint64_t tokenHash = static_cast<uint64_t>(token) + 0x9e3779b97f4a7c15;
      tokenHash = (tokenHash ^ (tokenHash >> 30)) * 0xbf58476d1ce4e5b9;
      tokenHash = (tokenHash ^ (tokenHash >> 27)) * 0x94d049bb133111eb;
      result += tokenHash ^ (tokenHash >> 31);
    }
    return result;
  }

  // Tokens that can be the outputs of an event instead of new ones, see TokenDeduplication. The tokens are in the
  // order of the outputs. Empty if there are none.
  std::vector<TokenID> existingTokensForOutputs(const std::vector<TokenID>& inputTokens,
                                                const std::vector<AtomsVector>& outputs,
                                                const std::vector<TokenID>& context,
                                                const uint64_t contextHash) const {
    if (outputs.empty()) return {};

    // The event returns the state to what it was before it.
    auto result = tokensForOutputs(inputTokens, outputs, context);
    if (!result.empty()) return result;

    const auto contextEventsIterator = contextHashesToEvents_.find(contextHash);
    if (contextEventsIterator == contextHashesToEvents_.end()) return {};
    for (const auto& eventID : contextEventsIterator->second) {
      const auto& event = causalGraph_.events()[eventID];
      for (const auto* candidateTokens : {&event.outputTokens, &event.inputTokens}) {
        result = tokensForOutputs(*candidateTokens, outputs, context);
        // Different contexts can have the same hash.
        if (!result.empty() && causalGraph_.contextTokens(event.inputTokens) == context) return result;
      }
    }
    return {};
  }

  // The candidates in the order in which they are the outputs with their new atoms (the negative ones) named as
  // different atoms that no context token has. Empty if there is no such order.
  std::vector<TokenID> tokensForOutputs(const std::vector<TokenID>& candidateTokens,
                                        const std::vector<AtomsVector>& outputs,
                                        const std::vector<TokenID>& context) const {
    if (candidateTokens.size() != outputs.size()) return {};
    std::unordered_set<Atom> namedAtoms;
    for (const auto& output : outputs) {
      for (const auto& atom : output) {
        if (atom > 0) namedAtoms.insert(atom);
      }
    }
    std::vector<TokenID> result(outputs.size(), -1);
    std::unordered_map<Atom, Atom> names;
    if (nameOutputs(0, candidateTokens, outputs, context, &namedAtoms, &names, &result)) {
      return result;
    } else {
      return {};
    }
  }

  bool nameOutputs(const size_t outputIndex,
                   const std::vector<TokenID>& candidateTokens,
                   const std::vector<AtomsVector>& outputs,
                   const std::vector<TokenID>& context,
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
        } else if (namedAtoms->count(candidate[i]) || isAtomInTokens(candidate[i], context)) {
          isSame = false;
        } else {
          (*names)[output[i]] = candidate[i];
          namedAtoms->insert(candidate[i]);
          newlyNamedAtoms.push_back(output[i]);
        }
      }

      if (isSame) {
        (*result)[outputIndex] = candidateToken;
        if (nameOutputs(outputIndex + 1, candidateTokens, outputs, context, namedAtoms, names, result)) return true;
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
