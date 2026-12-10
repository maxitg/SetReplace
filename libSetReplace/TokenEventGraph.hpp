#ifndef LIBSETREPLACE_TOKENEVENTGRAPH_HPP_
#define LIBSETREPLACE_TOKENEVENTGRAPH_HPP_

#include <memory>
#include <vector>

#include "AtomsIndex.hpp"
#include "IDTypes.hpp"

namespace SetReplace {
/** @brief Match is a potential event that has not actualized yet.
 */
struct Match {
  /** @brief ID for the rule this match corresponds to.
   */
  RuleID rule;

  /** @brief Tokens matching the rule inputs.
   */
  std::vector<TokenID> inputTokens;
};

using MatchPtr = std::shared_ptr<const Match>;

/** @brief Event is an instantiated replacement that has taken place in the system.
 */
struct Event {
  /** @brief ID for the rule this event corresponds to.
   */
  const RuleID rule;

  /** @brief Tokens matching the rule inputs.
   */
  const std::vector<TokenID> inputTokens;

  /** @brief Tokens created from the rule outputs.
   */
  const std::vector<TokenID> outputTokens;

  /** @brief Layer of the causal graph this event belongs to.
   */
  const Generation generation;
};

/** @brief Type of separation between tokens.
 */
enum class SeparationType {
  Unknown,    // Lookup not possible (i.e., SeparationTrackingMethod is None)
  Identical,  // The token IDs requested are the same
  Timelike,   // One token causally depends on the another
  Spacelike,  // Tokens are compatible (created by an event)
  Branchlike  // Tokens are incompatible (created from the same expression)
};

using GetTokenSeparationFunc = std::function<SeparationType(const TokenID&, const TokenID&)>;

/** @brief Whether all the tokens exist after some history. If tokens have several creators, tokens that are pairwise
 spacelike separated do not always exist together.
 */
using GetTokensExistTogetherFunc = std::function<bool(const std::vector<TokenID>&)>;

/** @brief TokenEventGraph keeps track of causal relationships between events and tokens.
 @details It does not care and does not know about atoms at all because they are only used for matching. Tokens are
 only identified by IDs.
 */
class TokenEventGraph {
 public:
  /** @brief Whether and what kind of separation (timelike, spacelike, branchlike) between tokens should be
   tracked.
   @details This tracking is in general expensive, so it should be disabled if not needed. It is however much faster to
   precompute it during evolution than compute it on demand. Only supported for spacelike systems.
   */
  enum class SeparationTrackingMethod {
    None,             // lookup impossible
    DestroyerChoices  // O(events * tokens) in memory and time, O(tokens) lookup
  };

  /** @brief Creates a new TokenEventGraph with a given number of initial tokens.
   */
  explicit TokenEventGraph(int initialTokenCount, SeparationTrackingMethod separationTrackingMethod);

  /** @brief Adds a new event, names its output tokens, and returns their IDs.
   */
  std::vector<TokenID> addEvent(RuleID ruleID, const std::vector<TokenID>& inputTokens, int outputTokenCount);

  /** @brief Adds a new event that creates no tokens, its outputs are tokens that already exist.
   @details The creator events of the output tokens stay the same, so the separation of tokens does not change.
   */
  void addEventWithExistingOutputs(RuleID ruleID,
                                   const std::vector<TokenID>& inputTokens,
                                   const std::vector<TokenID>& outputTokens);

  /** @brief Sets the outputs of the last event, which should have none so far. Some of them can be tokens that already
   exist, the event becomes another creator of these tokens.
   @details The outputs to create are specified as -1, the result has the IDs of all outputs. The existing outputs
   should not be the inputs of any event yet, and the event should never be in one history with their other creators.
   That is known from canHappenTogether, which is why the event is added before its outputs. Such a token exists in a
   history with any one of its creators, so its separation from other tokens depends on which creator is chosen.
   */
  std::vector<TokenID> setLastEventAlternativeOutputs(const std::vector<TokenID>& outputTokens);

  /** @brief Tokens that exist next to the specified ones right after the smallest history that creates them.
   @details The specified tokens should be spacelike separated and have a unique history (see hasUniqueHistory).
   Requires SeparationTrackingMethod::DestroyerChoices.
   */
  std::vector<TokenID> contextTokens(const std::vector<TokenID>& tokens) const;

  /** @brief Whether there is only one smallest history that creates each of the tokens, which is the case if neither
   the tokens nor any tokens destroyed in that history have several creators.
   */
  bool hasUniqueHistory(const std::vector<TokenID>& tokens) const;

  /** @brief Whether there is a history in which all the events happen and after which all the tokens exist.
   @details Requires SeparationTrackingMethod::DestroyerChoices, yields false otherwise. The answers for pairs of events
   are kept, and they make the later questions about the events that follow them faster.
   */
  bool canHappenTogether(const std::vector<EventID>& events, const std::vector<TokenID>& tokens) const;

  /** @brief All events that create the token, the first one first.
   */
  std::vector<EventID> creatorEvents(TokenID token) const;

  /** @brief Events that can be the last ones of every history after which the tokens exist: all outputs of such an
   event are among the tokens, and one of them has no other creators. Without the event, its inputs exist instead of
   its outputs.
   @details The tokens should be sorted. The initial event is never returned.
   */
  std::vector<EventID> lastEventsBefore(const std::vector<TokenID>& sortedTokens) const;

  /** @brief Yields a vector of all events throughout history.
   @details This includes the initial event, so the size of the result is one larger than eventsCount().
   */
  const std::vector<Event>& events() const;

  /** @brief Total number of events.
   */
  size_t eventsCount() const;

  /** @brief Yields a vector of IDs for all tokens in the causal graph.
   */
  std::vector<TokenID> allTokenIDs() const;

  /** @brief Total number of tokens.
   */
  size_t tokenCount() const;

  /** @brief Generation for a given token.
   * @details This is the same as the generation of its creator event.
   */
  Generation tokenGeneration(TokenID id) const;

  /** @brief Largest generation of any event.
   */
  Generation largestGeneration() const;

  /** @brief Computes the separation type between tokens (timelike, spacelike or branchlike).
   @details Fails if SeparationTrackingMethod is disabled.
   */
  SeparationType tokenSeparation(TokenID first, TokenID second) const;

  /** @brief Number of destroyer events per token.
   */
  uint64_t destroyerEventsCount(TokenID id) const;

 private:
  class Implementation;
  std::shared_ptr<Implementation> implementation_;
};
}  // namespace SetReplace

#endif  // LIBSETREPLACE_TOKENEVENTGRAPH_HPP_
