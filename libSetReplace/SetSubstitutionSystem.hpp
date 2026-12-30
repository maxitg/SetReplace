#ifndef LIBSETREPLACE_SETSUBSTITUTIONSYSTEM_HPP_
#define LIBSETREPLACE_SETSUBSTITUTIONSYSTEM_HPP_

#include <cstddef>
#include <functional>
#include <limits>
#include <memory>
#include <optional>
#include <vector>

#include "HypergraphMatcher.hpp"
#include "IDTypes.hpp"
#include "TokenEventGraph.hpp"
#include "TokenMatcher.hpp"

namespace SetReplace {
/** @brief SetSubstitutionSystem decides which events happen in a system that replaces sets of tokens.
 * @details It does not know what the tokens are. The caller gets the next match, determines the outputs of the rule for
 * it, and adds the event.
 */
class SetSubstitutionSystem {
 public:
  static constexpr int64_t unlimited = std::numeric_limits<int64_t>::max();

  /** @brief Which of the possible events are allowed.
   * @var maxGeneration Tokens of this generation cannot be inputs of events.
   * @var maxDestroyerEvents Number of events that can have the same token as an input.
   * @var onlySpacelike Whether all inputs of an event should be able to exist at the same time. This is always the case
   * if maxDestroyerEvents is 1.
   */
  struct EventSelection {
    int64_t maxGeneration = unlimited;
    int64_t maxDestroyerEvents = unlimited;
    bool onlySpacelike = true;
  };

  using PatternMatchesPtr = std::shared_ptr<const TokenPatternMatches>;

  /** @brief Creates a new system.
   * @param patternVariableCounts number of variables in each of the patterns.
   * @param rules inputs of the rules, the IDs of which are their indices here.
   * @param initialTokens how each of the initial tokens matches the patterns.
   */
  SetSubstitutionSystem(const std::vector<size_t>& patternVariableCounts,
                        const std::vector<std::vector<TokenMatcher::RuleInput>>& rules,
                        const std::vector<PatternMatchesPtr>& initialTokens,
                        const EventSelection& eventSelection,
                        const HypergraphMatcher::OrderingSpec& orderingSpec);

  /** @brief Yields the match for the next event, or nothing if no more events are possible.
   */
  std::optional<Match> nextMatch(const std::function<bool()>& abortRequested);

  /** @brief Adds the event for a match returned by nextMatch, after which it is not returned again.
   * @param outputs how each of the tokens created by the event matches the patterns.
   */
  void addEvent(const Match& match, const std::vector<PatternMatchesPtr>& outputs);

  /** @brief Yields all tokens and events so far.
   */
  const TokenEventGraph& tokenEventGraph() const;

 private:
  class Implementation;
  std::shared_ptr<Implementation> implementation_;
};
}  // namespace SetReplace

#endif  // LIBSETREPLACE_SETSUBSTITUTIONSYSTEM_HPP_
