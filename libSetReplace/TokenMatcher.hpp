#ifndef LIBSETREPLACE_TOKENMATCHER_HPP_
#define LIBSETREPLACE_TOKENMATCHER_HPP_

#include <cstddef>
#include <functional>
#include <memory>
#include <optional>
#include <vector>

#include "IDTypes.hpp"
#include "OrderingSpec.hpp"
#include "TokenEventGraph.hpp"

namespace SetReplace {
/** @brief Identifiers for patterns that are matched to single tokens.
 */
using PatternID = int;

/** @brief Identifiers for values of pattern variables, which are the same if and only if the values are.
 */
using ValueID = int64_t;

/** @brief Used instead of a value if a token does not restrict the variable.
 */
constexpr ValueID anyValue = -1;

/** @brief All ways to match a token to each of the patterns, addressed as [patternID][way][variable of the pattern].
 */
using TokenPatternMatches = std::vector<std::vector<std::vector<ValueID>>>;

/** @brief TokenMatcher finds sequences of tokens that match the inputs of rules.
 * @details It does not know what the tokens and the patterns are. Instead, it is told how each token matches each
 * pattern on its own, and joins tokens that give the same values to the variables they share. This way, it can be used
 * for any tokens, not only for hyperedges.
 *
 * Every match has the newest token. So, it is found by searching for matches of each token with the older ones, and
 * there is no need to remember which matches these searches have already found. A search is only done once its matches
 * can be the next ones according to the ordering spec. Many tokens are removed before that, in which case their matches
 * are never searched for.
 *
 * If an old token stays without matches, the matches of newer tokens might have to be searched for before they are
 * needed if the ordering spec starts with the oldest tokens. Still, each rule only searches for matches of each token
 * once.
 *
 * To choose the next search, all rules are checked. So, this is not optimized for thousands of rules.
 */
class TokenMatcher {
 public:
  /** @brief Type of the error occurred during evaluation.
   */
  enum class Error { Aborted, InvalidRule, InvalidToken };

  /** @brief One of the inputs of a rule, which is matched to a single token.
   * @var variables For each variable of the pattern, the index of the variable of the rule. Variables with the same
   * index have the same value in all inputs of the rule. The indices should be small, as they are used to address
   * values.
   */
  struct RuleInput {
    PatternID pattern;
    std::vector<int> variables;
  };

  /** @brief Whether two tokens can be matched together. The result should never change, and should not depend on the
   * order of the tokens.
   */
  using TokensCompatibleFunc = std::function<bool(TokenID, TokenID)>;

  /** @brief Creates a new matcher without rules and tokens.
   * @param patternVariableCounts number of variables in each of the patterns.
   * @param orderingSpec in which order to return the matches. The matches that are the same in this order are sorted by
   * input tokens, and then by rules. If it has OrderingFunction::Any, the order after that is unspecified, and is
   * chosen to be fast. OrderingSpecError is thrown if it is invalid.
   * @param tokensCompatible if not specified, any tokens can be matched together.
   */
  TokenMatcher(const std::vector<size_t>& patternVariableCounts,
               const OrderingSpec& orderingSpec,
               TokensCompatibleFunc tokensCompatible = nullptr);

  /** @brief Adds a rule, which is matched to both existing and future tokens.
   * @details Several rules can have the same ID, for example, to match different numbers of tokens. If they have the
   * same match, it is only returned once, provided that all of them are added before that.
   */
  void addRule(RuleID ruleID, const std::vector<RuleInput>& inputs);

  /** @brief Adds a token, the ID of which should be larger than the IDs of all previous ones.
   * @details IDs should not have large gaps, as the memory use is proportional to the largest one.
   */
  void addToken(TokenID token, std::shared_ptr<const TokenPatternMatches> patternMatches);

  /** @brief Whether addToken accepts these matches. Otherwise, it throws Error::InvalidToken.
   */
  bool isValid(const std::shared_ptr<const TokenPatternMatches>& patternMatches) const;

  /** @brief Removes a token, and all matches that involve it.
   */
  void removeToken(TokenID token);

  /** @brief Yields the first match, or nothing if there are no matches. It is returned again until it is deleted.
   * @details If the same tokens match the inputs in several ways, it is still a single match.
   * @param abortRequested function that should return true if abort is requested, in which case Error::Aborted is
   * thrown. The matcher can still be used after that.
   */
  std::optional<Match> nextMatch(const std::function<bool()>& abortRequested);

  /** @brief Deletes a match returned by nextMatch, so that it is never returned again.
   */
  void deleteMatch(const Match& match);

 private:
  class Implementation;
  std::shared_ptr<Implementation> implementation_;
};
}  // namespace SetReplace

#endif  // LIBSETREPLACE_TOKENMATCHER_HPP_
