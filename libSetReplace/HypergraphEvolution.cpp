#include "HypergraphEvolution.hpp"

#include <algorithm>
#include <cstddef>
#include <functional>
#include <limits>
#include <map>
#include <memory>
#include <unordered_map>
#include <utility>
#include <vector>

namespace SetReplace {
namespace {
/** @brief Patterns for all different kinds of hyperedges in the inputs of rules.
 * @details For example, {-1, -2} and {-2, -3} are the same pattern {-1, -2} with different names of variables. {-1, -1}
 * and {-1, 5} are different patterns.
 */
class HyperedgePatterns {
 private:
  std::map<AtomsVector, PatternID> patternIDs_;  // variables are named -1, -2, ... in the order of appearance
  std::vector<AtomsVector> patterns_;
  std::vector<size_t> variableCounts_;
  SetSubstitutionSystem::PatternMatchesPtr noMatches_;

 public:
  /** @param ruleVariables indices of variables in the rule, to which the new ones are added.
   */
  TokenMatcher::RuleInput ruleInput(const AtomsVector& hyperedge, std::map<Atom, int>* ruleVariables) {
    AtomsVector pattern;
    std::vector<int> variables;
    for (const auto atom : hyperedge) {
      if (atom > 0) {
        pattern.push_back(atom);
        continue;
      }
      const auto variable = ruleVariables->emplace(atom, static_cast<int>(ruleVariables->size())).first->second;
      const auto position = std::ranges::find(variables, variable) - variables.begin();
      if (position == static_cast<ptrdiff_t>(variables.size())) variables.push_back(variable);
      pattern.push_back(-position - 1);
    }
    const auto [iterator, isNew] = patternIDs_.emplace(pattern, static_cast<PatternID>(patterns_.size()));
    if (isNew) {
      patterns_.push_back(pattern);
      variableCounts_.push_back(variables.size());
    }
    return {iterator->second, variables};
  }

  const std::vector<size_t>& variableCounts() const { return variableCounts_; }

  /** @brief How the hyperedge matches each of the patterns, all of which should already be added with ruleInput.
   */
  SetSubstitutionSystem::PatternMatchesPtr matches(const AtomsVector& hyperedge) {
    std::shared_ptr<TokenPatternMatches> result;
    for (size_t i = 0; i < patterns_.size(); ++i) {
      if (!hasSameSizeAndAtoms(patterns_[i], hyperedge)) continue;
      std::vector<ValueID> values(variableCounts_[i], anyValue);
      if (!matchVariables(patterns_[i], hyperedge, &values)) continue;
      if (!result) result = std::make_shared<TokenPatternMatches>(patterns_.size());
      (*result)[i].push_back(std::move(values));
    }
    if (result) return result;
    // There can be many hyperedges that don't match anything, so they share the same empty matches.
    if (!noMatches_) noMatches_ = std::make_shared<TokenPatternMatches>(patterns_.size());
    return noMatches_;
  }

 private:
  static bool hasSameSizeAndAtoms(const AtomsVector& pattern, const AtomsVector& hyperedge) {
    return std::ranges::equal(pattern, hyperedge, [](const Atom patternAtom, const Atom atom) {
      return patternAtom < 0 || patternAtom == atom;
    });
  }

  static bool matchVariables(const AtomsVector& pattern, const AtomsVector& hyperedge, std::vector<ValueID>* values) {
    for (size_t i = 0; i < pattern.size(); ++i) {
      if (pattern[i] > 0) continue;
      auto& value = (*values)[-pattern[i] - 1];
      if (value != anyValue && value != hyperedge[i]) return false;
      value = hyperedge[i];
    }
    return true;
  }
};
}  // namespace

class HypergraphEvolution::Implementation {
 private:
  const std::vector<Rule> rules_;
  std::vector<AtomsVector> tokens_;
  Atom largestAtom_;
  HyperedgePatterns patterns_;
  SetSubstitutionSystem system_;

 public:
  Implementation(const std::vector<Rule>& rules,
                 const std::vector<AtomsVector>& initialTokens,
                 const SetSubstitutionSystem::EventSelection& eventSelection,
                 const OrderingSpec& orderingSpec)
      : rules_(rules),
        tokens_(initialTokens),
        largestAtom_(largestAtom(rules, initialTokens)),
        system_(createSystem(eventSelection, orderingSpec)) {}

  int64_t evolve(const int64_t maxEvents, const std::function<bool()>& abortRequested) {
    int64_t eventsCount = 0;
    while (eventsCount < maxEvents) {
      if (abortRequested()) throw TokenMatcher::Error::Aborted;
      const auto match = system_.nextMatch(abortRequested);
      if (!match) break;
      const auto outputs = instantiateOutputs(*match);
      system_.addEvent(*match,
                       system_.canOutputsBeInputs(*match)
                           ? patternMatches(outputs)
                           : std::vector<SetSubstitutionSystem::PatternMatchesPtr>(outputs.size()));
      system_.deleteMatch(*match);
      tokens_.insert(tokens_.end(), outputs.begin(), outputs.end());
      ++eventsCount;
    }
    return eventsCount;
  }

  const std::vector<AtomsVector>& tokens() const { return tokens_; }

  const std::vector<Event>& events() const { return system_.tokenEventGraph().events(); }

 private:
  // New atoms should be different from the ones in rules, which are not necessarily in the tokens.
  static Atom largestAtom(const std::vector<Rule>& rules, const std::vector<AtomsVector>& initialTokens) {
    Atom result = 0;
    for (const auto& token : initialTokens) {
      for (const auto atom : token) {
        if (atom <= 0) throw Error::NonPositiveAtoms;
        result = std::max(result, atom);
      }
    }
    for (const auto& rule : rules) {
      for (const auto* hyperedges : {&rule.inputs, &rule.outputs}) {
        for (const auto& hyperedge : *hyperedges) {
          for (const auto atom : hyperedge) {
            if (atom == 0) throw Error::ZeroAtomsInRules;
            result = std::max(result, atom);
          }
        }
      }
    }
    return result;
  }

  SetSubstitutionSystem createSystem(const SetSubstitutionSystem::EventSelection& eventSelection,
                                     const OrderingSpec& orderingSpec) {
    std::vector<std::vector<TokenMatcher::RuleInput>> ruleInputs;
    for (const auto& rule : rules_) {
      auto& inputs = ruleInputs.emplace_back();
      std::map<Atom, int> variables;
      for (const auto& input : rule.inputs) inputs.push_back(patterns_.ruleInput(input, &variables));
    }
    // Tokens can only be matched to patterns once the patterns of all rules are known.
    SetSubstitutionSystem result(patterns_.variableCounts(), patternMatches(tokens_), eventSelection, orderingSpec);
    for (size_t rule = 0; rule < ruleInputs.size(); ++rule) result.addRule(static_cast<RuleID>(rule), ruleInputs[rule]);
    return result;
  }

  std::vector<SetSubstitutionSystem::PatternMatchesPtr> patternMatches(const std::vector<AtomsVector>& tokens) {
    std::vector<SetSubstitutionSystem::PatternMatchesPtr> result;
    result.reserve(tokens.size());
    for (const auto& token : tokens) result.push_back(patterns_.matches(token));
    return result;
  }

  std::vector<AtomsVector> instantiateOutputs(const Match& match) {
    const auto& [inputs, outputs] = rules_[match.rule];
    std::unordered_map<Atom, Atom> variableValues;
    for (size_t i = 0; i < inputs.size(); ++i) {
      const auto& token = tokens_[match.inputTokens[i]];
      for (size_t j = 0; j < token.size(); ++j) variableValues.emplace(inputs[i][j], token[j]);
    }
    auto result = outputs;
    for (auto& token : result) {
      for (auto& atom : token) {
        if (atom > 0) continue;
        const auto [iterator, isNew] = variableValues.emplace(atom, 0);
        if (isNew) iterator->second = createAtom();
        atom = iterator->second;
      }
    }
    return result;
  }

  Atom createAtom() {
    if (largestAtom_ == std::numeric_limits<Atom>::max()) throw Error::AtomCountOverflow;
    return ++largestAtom_;
  }
};

HypergraphEvolution::HypergraphEvolution(const std::vector<Rule>& rules,
                                         const std::vector<AtomsVector>& initialTokens,
                                         const SetSubstitutionSystem::EventSelection& eventSelection,
                                         const OrderingSpec& orderingSpec)
    : implementation_(std::make_shared<Implementation>(rules, initialTokens, eventSelection, orderingSpec)) {}

int64_t HypergraphEvolution::evolve(const int64_t maxEvents, const std::function<bool()>& abortRequested) {
  return implementation_->evolve(maxEvents, abortRequested);
}

const std::vector<AtomsVector>& HypergraphEvolution::tokens() const { return implementation_->tokens(); }

const std::vector<Event>& HypergraphEvolution::events() const { return implementation_->events(); }
}  // namespace SetReplace
