#ifndef LIBSETREPLACE_SETSUBSTITUTIONSYSTEM_HPP_
#define LIBSETREPLACE_SETSUBSTITUTIONSYSTEM_HPP_

#include <cstddef>
#include <cstdint>
#include <functional>
#include <limits>
#include <memory>
#include <optional>
#include <vector>

#include "IDTypes.hpp"
#include "OrderingSpec.hpp"
#include "TokenEventGraph.hpp"
#include "TokenMatcher.hpp"

namespace SetReplace {
/** @brief SetSubstitutionSystem decides which events happen in a system that replaces sets of tokens.
 * @details It does not know what the tokens are. The caller gets the next match, determines the outputs of the rule for
 * it, adds the event, and deletes the match. There can also be several events for the same match, or none at all.
 */
class SetSubstitutionSystem {
 public:
  /** @brief Type of the error occurred during evaluation.
   */
  enum class Error { InvalidMatch };

  static constexpr int64_t unlimited = std::numeric_limits<int64_t>::max();

  /** @brief Which of the possible events are allowed.
   * @details Rules without inputs have a single match, which is always allowed.
   * @var maxGeneration Tokens of this generation cannot be inputs of events.
   * @var maxDestroyerEvents Maximum number of events that can have the same token as an input.
   * @var onlySpacelike Whether all inputs of an event should be able to exist at the same time. This is always the case
   * if maxDestroyerEvents is 1.
   */
  struct EventSelection {
    int64_t maxGeneration = unlimited;
    int64_t maxDestroyerEvents = unlimited;
    bool onlySpacelike = true;
  };

  using PatternMatchesPtr = std::shared_ptr<const TokenPatternMatches>;

  /** @brief Creates a new system without rules.
   * @details TokenMatcher::Error is thrown if initialTokens don't fit the patterns, and OrderingSpecError if
   * orderingSpec is invalid.
   * @param patternVariableCounts number of variables in each of the patterns.
   * @param initialTokens how each of the initial tokens matches the patterns.
   */
  SetSubstitutionSystem(const std::vector<size_t>& patternVariableCounts,
                        const std::vector<PatternMatchesPtr>& initialTokens,
                        const EventSelection& eventSelection,
                        const OrderingSpec& orderingSpec);

  /** @brief Adds a rule, which is matched to both existing and future tokens.
   * @details Each input is a single token. So, a rule that matches different numbers of tokens, such as the one with
   * {a__} on the left-hand side in Wolfram Language, should be added separately for each of these numbers, with the
   * same ID. This can be done during the evolution, for example, if larger numbers are only possible once there are
   * enough tokens. TokenMatcher::Error is thrown if the inputs don't fit the patterns.
   */
  void addRule(RuleID ruleID, const std::vector<TokenMatcher::RuleInput>& inputs);

  /** @brief Yields the match for the next event, or nothing if no more events are possible.
   * @details The same match is returned until it is deleted, one of its tokens cannot be an input anymore, or there is
   * a new match that goes before it.
   * @param abortRequested function that should return true if abort is requested, in which case
   * TokenMatcher::Error::Aborted is thrown. The system can still be used after that.
   */
  std::optional<Match> nextMatch(const std::function<bool()>& abortRequested);

  /** @brief Whether tokens created by an event for the match can be inputs of other events.
   */
  bool canOutputsBeInputs(const Match& match) const;

  /** @brief Adds an event for a match returned by nextMatch. It does not delete the match.
   * @details Error::InvalidMatch is thrown if one of the inputs already has the maximum number of destroyer events, and
   * TokenMatcher::Error::InvalidToken if outputs don't fit the patterns. Nothing changes in these cases.
   * @param outputs how each of the tokens created by the event matches the patterns. These are only used, and can only
   * be null, depending on canOutputsBeInputs.
   */
  void addEvent(const Match& match, const std::vector<PatternMatchesPtr>& outputs);

  /** @brief Deletes a match returned by nextMatch, so that it is never returned again, unless a rule with the same ID
   * and the same match is added after that.
   */
  void deleteMatch(const Match& match);

  /** @brief Yields all tokens and events so far.
   */
  const TokenEventGraph& tokenEventGraph() const;

 private:
  class Implementation;
  std::shared_ptr<Implementation> implementation_;
};
}  // namespace SetReplace

#endif  // LIBSETREPLACE_SETSUBSTITUTIONSYSTEM_HPP_
