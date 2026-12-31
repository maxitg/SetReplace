#ifndef LIBSETREPLACE_HYPERGRAPHEVOLUTION_HPP_
#define LIBSETREPLACE_HYPERGRAPHEVOLUTION_HPP_

#include <cstdint>
#include <functional>
#include <memory>
#include <vector>

#include "HypergraphMatcher.hpp"
#include "IDTypes.hpp"
#include "SetSubstitutionSystem.hpp"
#include "TokenEventGraph.hpp"

namespace SetReplace {
/** @brief HypergraphEvolution evolves a SetSubstitutionSystem the tokens of which are hyperedges.
 * @details It will replace HypergraphSubstitutionSystem once it supports all of its features.
 */
class HypergraphEvolution {
 public:
  /** @brief Type of the error occurred during evaluation.
   */
  enum class Error { NonPositiveAtoms, ZeroAtomsInRules, AtomCountOverflow };

  /** @brief Hyperedges to replace, and hyperedges to replace them with.
   * @details Positive atoms are the same as in the tokens. Negative atoms are variables, and the ones that are only in
   * outputs are new atoms created by each event. Unlike in HypergraphSubstitutionSystem, the inputs don't have to be
   * connected.
   */
  struct Rule {
    std::vector<AtomsVector> inputs;
    std::vector<AtomsVector> outputs;
  };

  /** @brief Creates a new evolution, which only has the initial event.
   * @details Error::NonPositiveAtoms is thrown if they are in initialTokens, Error::ZeroAtomsInRules if 0 is in rules,
   * and HypergraphMatcher::Error if orderingSpec is invalid.
   */
  HypergraphEvolution(const std::vector<Rule>& rules,
                      const std::vector<AtomsVector>& initialTokens,
                      const SetSubstitutionSystem::EventSelection& eventSelection,
                      const HypergraphMatcher::OrderingSpec& orderingSpec);

  /** @brief Adds up to maxEvents events, and yields their number. It is only smaller than maxEvents if no more events
   * are possible.
   * @param abortRequested function that should return true if abort is requested, in which case
   * TokenMatcher::Error::Aborted is thrown. The events added before that are kept, and the evolution can be continued.
   * Error::AtomCountOverflow is thrown if there are no more atoms.
   */
  int64_t evolve(int64_t maxEvents, const std::function<bool()>& abortRequested);

  /** @brief Atoms of all tokens, past and present.
   */
  const std::vector<AtomsVector>& tokens() const;

  /** @brief All events including the initial one.
   */
  const std::vector<Event>& events() const;

 private:
  class Implementation;
  std::shared_ptr<Implementation> implementation_;
};
}  // namespace SetReplace

#endif  // LIBSETREPLACE_HYPERGRAPHEVOLUTION_HPP_
