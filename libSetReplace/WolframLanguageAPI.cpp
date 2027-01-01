#include "WolframLanguageAPI.hpp"

#include <algorithm>
// NOLINTNEXTLINE(build/c++11)
#include <chrono>  // <chrono> is banned in Chromium, so cpplint flags it https://stackoverflow.com/a/33653404/905496
#include <iterator>
#include <limits>
#include <memory>
#include <optional>
#include <random>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "HypergraphEvolution.hpp"
#include "HypergraphSubstitutionSystem.hpp"
#include "SetSubstitutionSystem.hpp"

namespace SetReplace {
namespace {
// These are global variables that keep all systems returned to Wolfram Language until they are no longer referenced.
// Pointers are not returned directly for security reasons.
using SystemID = mint;
// We use a pointer here because map key insertion (hypergraphManageInstance) is separate from map value insertion
// (hypergraphInitialize). Until the value is inserted, the set is nullptr.
std::unordered_map<SystemID, std::unique_ptr<HypergraphSubstitutionSystem>> hypergraphSubstitutionSystems_;

/** @brief Either acquires or a releases a set, depending on the mode.
 */
void hypergraphSubstitutionSystemManageInstance([[maybe_unused]] WolframLibraryData libData, mbool mode, mint id) {
  if (mode == 0) {
    hypergraphSubstitutionSystems_.emplace(id, nullptr);
  } else {
    hypergraphSubstitutionSystems_.erase(id);
  }
}

/** @brief A system for which Wolfram Language determines the outputs of events.
 */
struct DrivenSetSubstitutionSystem {
  std::vector<size_t> patternVariableCounts;
  SetSubstitutionSystem system;
  std::optional<Match> match;  // the one that was returned last
};

std::unordered_map<SystemID, std::unique_ptr<DrivenSetSubstitutionSystem>> setSubstitutionSystems_;

void setSubstitutionSystemManageInstance([[maybe_unused]] WolframLibraryData libData, mbool mode, mint id) {
  if (mode == 0) {
    setSubstitutionSystems_.emplace(id, nullptr);
  } else {
    setSubstitutionSystems_.erase(id);
  }
}

mint getData(const mint* data, const mint& length, const mint& index) {
  if (index >= length || index < 0) {
    throw LIBRARY_FUNCTION_ERROR;
  } else {
    return data[index];
  }
}

// Reads the number of elements that follow. Each of them takes at least one integer, so invalid data can't make us
// allocate more memory than its own size.
size_t getCount(const mint* data, const mint& length, mint* readIndex) {
  const mint count = getData(data, length, (*readIndex)++);
  if (count < 0 || count > length - *readIndex) throw LIBRARY_FUNCTION_ERROR;
  return static_cast<size_t>(count);
}

std::vector<AtomsVector> getNextHypergraph(const mint& tensorLength, const mint* tensorData, mint* startReadIndex) {
  const auto getDataFunc = [&tensorData, &tensorLength, startReadIndex]() -> mint {
    return getData(tensorData, tensorLength, (*startReadIndex)++);
  };

  std::vector<AtomsVector> atomVectors(getCount(tensorData, tensorLength, startReadIndex));
  for (auto& currentToken : atomVectors) {
    const auto tokenLength = getCount(tensorData, tensorLength, startReadIndex);
    currentToken.reserve(tokenLength);
    for (size_t atomIndex = 0; atomIndex < tokenLength; ++atomIndex) {
      currentToken.emplace_back(static_cast<Atom>(getDataFunc()));
    }
  }
  return atomVectors;
}

std::vector<Rule> getRules(WolframLibraryData libData, MTensor rulesTensor, MTensor selectionFunctionsTensor) {
  const mint rulesTensorLength = libData->MTensor_getFlattenedLength(rulesTensor);
  const mint* rulesTensorData = libData->MTensor_getIntegerData(rulesTensor);
  const mint selectionFunctionsTensorLength = libData->MTensor_getFlattenedLength(selectionFunctionsTensor);
  const mint* selectionFunctionsTensorData = libData->MTensor_getIntegerData(selectionFunctionsTensor);
  mint rulesReadIndex = 0;
  const auto getRulesData = [&rulesTensorData, &rulesTensorLength, &rulesReadIndex]() -> mint {
    return getData(rulesTensorData, rulesTensorLength, rulesReadIndex++);
  };

  const mint rulesCount = getRulesData();
  if (rulesCount != selectionFunctionsTensorLength) {
    throw LIBRARY_FUNCTION_ERROR;
  }
  std::vector<Rule> rules;
  rules.reserve(rulesCount);
  for (mint ruleIndex = 0; ruleIndex < rulesCount; ++ruleIndex) {
    if (getRulesData() != 2) {
      throw LIBRARY_FUNCTION_ERROR;
    } else {
      rules.emplace_back(Rule{getNextHypergraph(rulesTensorLength, rulesTensorData, &rulesReadIndex),
                              getNextHypergraph(rulesTensorLength, rulesTensorData, &rulesReadIndex),
                              static_cast<EventSelectionFunction>(
                                  getData(selectionFunctionsTensorData, selectionFunctionsTensorLength, ruleIndex))});
    }
  }
  return rules;
}

std::vector<AtomsVector> getHypergraph(WolframLibraryData libData, MTensor setTensor) {
  const mint tensorLength = libData->MTensor_getFlattenedLength(setTensor);
  mint readIndex = 0;
  auto result = getNextHypergraph(tensorLength, libData->MTensor_getIntegerData(setTensor), &readIndex);
  if (readIndex != tensorLength) throw LIBRARY_FUNCTION_ERROR;
  return result;
}

OrderingSpec getOrderingSpec(WolframLibraryData libData, MTensor orderingSpecTensor) {
  mint tensorLength = libData->MTensor_getFlattenedLength(orderingSpecTensor);
  mint* tensorData = libData->MTensor_getIntegerData(orderingSpecTensor);
  OrderingSpec result;
  result.reserve(tensorLength);
  for (mint i = 0; i < tensorLength; i += 2) {
    result.emplace_back(std::make_pair(static_cast<OrderingFunction>(getData(tensorData, tensorLength, i)),
                                       static_cast<OrderingDirection>(getData(tensorData, tensorLength, i + 1))));
  }
  return result;
}

HypergraphSubstitutionSystem::StepSpecification getStepSpec(WolframLibraryData libData, MTensor stepsTensor) {
  mint tensorLength = libData->MTensor_getFlattenedLength(stepsTensor);
  constexpr mint specLength = 5;
  if (tensorLength != specLength) {
    throw LIBRARY_FUNCTION_ERROR;
  } else {
    mint* tensorData = libData->MTensor_getIntegerData(stepsTensor);
    std::vector<int64_t> stepSpecElements(specLength);
    for (mint k = 0; k < specLength; ++k) {
      stepSpecElements[k] = static_cast<int64_t>(getData(tensorData, specLength, k));
      if (stepSpecElements[k] < 0) throw LIBRARY_FUNCTION_ERROR;
    }

    return HypergraphSubstitutionSystem::StepSpecification{
        stepSpecElements[0], stepSpecElements[1], stepSpecElements[2], stepSpecElements[3], stepSpecElements[4]};
  }
}

MTensor putHypergraph(const std::vector<AtomsVector>& tokens, WolframLibraryData libData) {
  // count + atoms list pointer for each token + an extra pointer at the end to the element one past the end
  size_t tensorLength = 1 + (tokens.size() + 1);

  // Atoms are next, positions to which are referenced in each token spec.
  // This is where the first atom will be located.
  size_t atomsPointer = tensorLength + 1;
  for (const auto& token : tokens) {
    tensorLength += token.size();
  }

  const mint dimensions[1] = {static_cast<mint>(tensorLength)};
  MTensor output;
  libData->MTensor_new(MType_Integer, 1, dimensions, &output);

  mint writeIndex = 0;
  mint position[1];
  const auto appendToTensor = [libData, &writeIndex, &position, &output](const std::vector<mint>& numbers) {
    for (const auto number : numbers) {
      position[0] = ++writeIndex;
      libData->MTensor_setInteger(output, position, number);
    }
  };

  appendToTensor({static_cast<mint>(tokens.size())});
  for (const auto& token : tokens) {
    appendToTensor({static_cast<mint>(atomsPointer)});
    atomsPointer += token.size();
  }
  appendToTensor({static_cast<mint>(atomsPointer)});

  for (const auto& token : tokens) {
    appendToTensor(token);
  }

  return output;
}

MTensor putEvents(const std::vector<Event>& events, WolframLibraryData libData) {
  // ruleID + input tokens pointer + output tokens pointer + generation
  // add fake rule ID and generation at the end to specify the length of the last token
  size_t tensorLength = 1 + 4 * (events.size() + 1);

  size_t inputsPointer = tensorLength + 1;
  size_t outputsPointer = tensorLength + 1;
  for (const auto& event : events) {
    tensorLength += event.inputTokens.size() + event.outputTokens.size();
    outputsPointer += event.inputTokens.size();
  }

  const mint dimensions[1] = {static_cast<mint>(tensorLength)};
  MTensor output;
  libData->MTensor_new(MType_Integer, 1, dimensions, &output);

  mint writeIndex = 0;
  mint position[1];
  const auto appendToTensor = [libData, &writeIndex, &position, &output](const std::vector<mint>& numbers) {
    for (const auto number : numbers) {
      position[0] = ++writeIndex;
      libData->MTensor_setInteger(output, position, number);
    }
  };

  appendToTensor({static_cast<mint>(events.size())});
  for (const auto& event : events) {
    appendToTensor({static_cast<mint>(event.rule),
                    static_cast<mint>(inputsPointer),
                    static_cast<mint>(outputsPointer),
                    static_cast<mint>(event.generation)});
    inputsPointer += event.inputTokens.size();
    outputsPointer += event.outputTokens.size();
  }

  // Put fake event at the end so that the length of final token can be determined on WL side.
  constexpr TokenID fakeRule = -2;
  constexpr Generation fakeGeneration = -1;
  appendToTensor({static_cast<mint>(fakeRule),
                  static_cast<mint>(inputsPointer),
                  static_cast<mint>(outputsPointer),
                  static_cast<mint>(fakeGeneration)});

  for (const auto& event : events) {
    appendToTensor(event.inputTokens);
    outputsPointer += event.inputTokens.size();
  }

  for (const auto& event : events) {
    appendToTensor(event.outputTokens);
  }

  return output;
}

int hypergraphSubstitutionSystemCreate(WolframLibraryData libData,
                                       mint argc,
                                       const MArgument* argv,
                                       [[maybe_unused]] MArgument result) {
  if (argc != 8) {
    return LIBRARY_FUNCTION_ERROR;
  }

  SystemID thisSystemID;
  std::vector<Rule> rules;
  std::vector<AtomsVector> initialTokens;
  uint64_t maxDestroyerEvents;
  OrderingSpec orderingSpec;
  HypergraphMatcher::EventDeduplication eventDeduplication;
  unsigned int randomSeed;
  try {
    thisSystemID = MArgument_getInteger(argv[0]);
    rules = getRules(libData, MArgument_getMTensor(argv[1]), MArgument_getMTensor(argv[2]));
    initialTokens = getHypergraph(libData, MArgument_getMTensor(argv[3]));
    maxDestroyerEvents = MArgument_getInteger(argv[4]);
    orderingSpec = getOrderingSpec(libData, MArgument_getMTensor(argv[5]));
    eventDeduplication = static_cast<HypergraphMatcher::EventDeduplication>(MArgument_getInteger(argv[6]));
    randomSeed = static_cast<unsigned int>(MArgument_getInteger(argv[7]));
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  try {
    hypergraphSubstitutionSystems_[thisSystemID] = std::make_unique<HypergraphSubstitutionSystem>(
        rules, initialTokens, maxDestroyerEvents, orderingSpec, eventDeduplication, randomSeed);
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  return LIBRARY_NO_ERROR;
}

std::function<bool()> shouldAbort(WolframLibraryData libData) {
  return [libData]() { return static_cast<bool>(libData->AbortQ()); };
}

HypergraphSubstitutionSystem& hypergraphSubstitutionSystemFromID(const SystemID id) {
  const auto setIDIterator = hypergraphSubstitutionSystems_.find(id);
  // The value is nullptr if the ID was registered, but hypergraphSubstitutionSystemCreate has not succeeded for it.
  if (setIDIterator != hypergraphSubstitutionSystems_.end() && setIDIterator->second) {
    return *setIDIterator->second;
  } else {
    throw LIBRARY_FUNCTION_ERROR;
  }
}

int hypergraphSubstitutionSystemReplace(WolframLibraryData libData,
                                        mint argc,
                                        MArgument* argv,
                                        [[maybe_unused]] MArgument result) {
  if (argc != 3) {
    return LIBRARY_FUNCTION_ERROR;
  }

  const SystemID systemID = MArgument_getInteger(argv[0]);
  HypergraphSubstitutionSystem::StepSpecification stepSpec;
  try {
    stepSpec = getStepSpec(libData, MArgument_getMTensor(argv[1]));
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  const double timeConstraintWL = MArgument_getReal(argv[2]);
  auto timeConstraint = HypergraphSubstitutionSystem::timeConstraintDisabled;
  // Converting a value that does not fit into steady_clock::duration is undefined behavior (on x86-64, it gives an
  // immediate time out), and such a constraint can never be reached anyway, so it is treated as disabled.
  const std::chrono::duration<double, std::chrono::steady_clock::period> timeConstraintTicks =
      std::chrono::duration<double>(timeConstraintWL);
  if (timeConstraintWL > 0 &&
      timeConstraintTicks.count() < static_cast<double>(HypergraphSubstitutionSystem::timeConstraintDisabled.count())) {
    timeConstraint = std::chrono::duration_cast<std::chrono::steady_clock::duration>(timeConstraintTicks);
  }

  try {
    hypergraphSubstitutionSystemFromID(systemID).replace(stepSpec, shouldAbort(libData), timeConstraint);
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  return LIBRARY_NO_ERROR;
}

int hypergraphSubstitutionSystemTokens(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  if (argc != 1) {
    return LIBRARY_FUNCTION_ERROR;
  }

  const SystemID systemID = MArgument_getInteger(argv[0]);

  std::vector<AtomsVector> tokens;
  try {
    tokens = hypergraphSubstitutionSystemFromID(systemID).tokens();
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  MArgument_setMTensor(result, putHypergraph(tokens, libData));

  return LIBRARY_NO_ERROR;
}

int hypergraphSubstitutionSystemEvents(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  if (argc != 1) {
    return LIBRARY_FUNCTION_ERROR;
  }

  const SystemID systemID = MArgument_getInteger(argv[0]);

  try {
    const auto& events = hypergraphSubstitutionSystemFromID(systemID).events();
    MArgument_setMTensor(result, putEvents(events, libData));
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  return LIBRARY_NO_ERROR;
}

int hypergraphSubstitutionSystemMaxCompleteGeneration(WolframLibraryData libData,
                                                      mint argc,
                                                      MArgument* argv,
                                                      MArgument result) {
  if (argc != 1) {
    return LIBRARY_FUNCTION_ERROR;
  }

  const SystemID systemID = MArgument_getInteger(argv[0]);

  Generation maxCompleteGeneration;
  try {
    maxCompleteGeneration = hypergraphSubstitutionSystemFromID(systemID).maxCompleteGeneration(shouldAbort(libData));
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  MArgument_setInteger(result, maxCompleteGeneration);

  return LIBRARY_NO_ERROR;
}

int hypergraphSubstitutionSystemTerminationReason([[maybe_unused]] WolframLibraryData,
                                                  mint argc,
                                                  MArgument* argv,
                                                  MArgument result) {
  if (argc != 1) {
    return LIBRARY_FUNCTION_ERROR;
  }

  const SystemID systemID = MArgument_getInteger(argv[0]);

  HypergraphSubstitutionSystem::TerminationReason terminationReason;
  try {
    terminationReason = hypergraphSubstitutionSystemFromID(systemID).terminationReason();
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  MArgument_setInteger(result, static_cast<int>(terminationReason));

  return LIBRARY_NO_ERROR;
}

std::vector<HypergraphEvolution::Rule> getEvolutionRules(WolframLibraryData libData, MTensor rulesTensor) {
  const mint tensorLength = libData->MTensor_getFlattenedLength(rulesTensor);
  const mint* tensorData = libData->MTensor_getIntegerData(rulesTensor);
  mint readIndex = 0;
  std::vector<HypergraphEvolution::Rule> rules(getCount(tensorData, tensorLength, &readIndex));
  for (auto& rule : rules) {
    if (getData(tensorData, tensorLength, readIndex++) != 2) throw LIBRARY_FUNCTION_ERROR;
    rule.inputs = getNextHypergraph(tensorLength, tensorData, &readIndex);
    rule.outputs = getNextHypergraph(tensorLength, tensorData, &readIndex);
  }
  if (readIndex != tensorLength) throw LIBRARY_FUNCTION_ERROR;
  return rules;
}

MTensor putEvolution(const std::vector<AtomsVector>& tokens,
                     const std::vector<Event>& events,
                     WolframLibraryData libData) {
  size_t tensorLength = 2 + tokens.size() + 4 * events.size();
  for (const auto& token : tokens) tensorLength += token.size();
  for (const auto& event : events) tensorLength += event.inputTokens.size();

  const mint dimensions[1] = {static_cast<mint>(tensorLength)};
  MTensor result;
  if (libData->MTensor_new(MType_Integer, 1, dimensions, &result) != LIBRARY_NO_ERROR) throw LIBRARY_FUNCTION_ERROR;
  mint* data = libData->MTensor_getIntegerData(result);
  *data++ = static_cast<mint>(tokens.size());
  *data++ = static_cast<mint>(events.size());
  for (const auto& token : tokens) *data++ = static_cast<mint>(token.size());
  for (const auto& event : events) *data++ = event.rule;
  for (const auto& event : events) *data++ = event.generation;
  for (const auto& event : events) *data++ = static_cast<mint>(event.inputTokens.size());
  for (const auto& event : events) *data++ = static_cast<mint>(event.outputTokens.size());
  for (const auto& token : tokens) data = std::copy(token.begin(), token.end(), data);
  for (const auto& event : events) data = std::copy(event.inputTokens.begin(), event.inputTokens.end(), data);
  return result;
}

/** @brief Reads the limit at a given index of a list of non-negative limits.
 */
int64_t getLimit(WolframLibraryData libData, MTensor limitsTensor, const mint index) {
  const auto limit =
      getData(libData->MTensor_getIntegerData(limitsTensor), libData->MTensor_getFlattenedLength(limitsTensor), index);
  if (limit < 0) throw LIBRARY_FUNCTION_ERROR;
  return limit;
}

int hypergraphEvolve(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  if (argc != 4) {
    return LIBRARY_FUNCTION_ERROR;
  }

  try {
    const auto rules = getEvolutionRules(libData, MArgument_getMTensor(argv[0]));
    const auto initialTokens = getHypergraph(libData, MArgument_getMTensor(argv[1]));
    const auto limits = MArgument_getMTensor(argv[2]);
    const auto orderingSpec = getOrderingSpec(libData, MArgument_getMTensor(argv[3]));

    HypergraphEvolution evolution(
        rules, initialTokens, {getLimit(libData, limits, 0), getLimit(libData, limits, 1)}, orderingSpec);
    evolution.evolve(getLimit(libData, limits, 2), shouldAbort(libData));
    MArgument_setMTensor(result, putEvolution(evolution.tokens(), evolution.events(), libData));
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }

  return LIBRARY_NO_ERROR;
}

template <typename Result, typename Value>
Result checkedCast(const Value value) {
  if (!std::in_range<Result>(value)) throw LIBRARY_FUNCTION_ERROR;
  return static_cast<Result>(value);
}

/** @brief Runs a function that uses a system with the ID in the first argument.
 */
int withSetSubstitutionSystem(mint argc, const mint expectedArgc, MArgument* argv, const auto& function) {
  if (argc != expectedArgc) return LIBRARY_FUNCTION_ERROR;
  try {
    const auto iterator = setSubstitutionSystems_.find(MArgument_getInteger(argv[0]));
    if (iterator == setSubstitutionSystems_.end() || !iterator->second) return LIBRARY_FUNCTION_ERROR;
    function(iterator->second.get());
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }
  return LIBRARY_NO_ERROR;
}

/** @brief Reads how each of the tokens matches the patterns. For each token and pattern, there is a number of ways to
 * match it, which is followed by the values of the variables for each of them.
 */
std::vector<SetSubstitutionSystem::PatternMatchesPtr> getPatternMatches(
    WolframLibraryData libData,
    MTensor tensor,
    const std::vector<size_t>& patternVariableCounts,
    const mint tokensCount) {
  const mint tensorLength = libData->MTensor_getFlattenedLength(tensor);
  const mint* tensorData = libData->MTensor_getIntegerData(tensor);
  mint readIndex = 0;
  if (tokensCount < 0) throw LIBRARY_FUNCTION_ERROR;
  std::vector<SetSubstitutionSystem::PatternMatchesPtr> result;
  for (mint token = 0; token < tokensCount; ++token) {
    auto patternMatches = std::make_shared<TokenPatternMatches>(patternVariableCounts.size());
    for (size_t pattern = 0; pattern < patternVariableCounts.size(); ++pattern) {
      const auto waysCount = getData(tensorData, tensorLength, readIndex++);
      const auto variablesCount = static_cast<mint>(patternVariableCounts[pattern]);
      // There is only one way to match a pattern without variables.
      const mint maxWaysCount = variablesCount == 0 ? 1 : (tensorLength - readIndex) / variablesCount;
      if (waysCount < 0 || waysCount > maxWaysCount) throw LIBRARY_FUNCTION_ERROR;
      if (waysCount == 0) continue;
      auto& ways = (*patternMatches)[pattern];
      ways.assign(waysCount, std::vector<ValueID>(variablesCount));
      for (auto& values : ways) {
        for (auto& value : values) value = getData(tensorData, tensorLength, readIndex++);
      }
    }
    result.push_back(std::move(patternMatches));
  }
  if (readIndex != tensorLength) throw LIBRARY_FUNCTION_ERROR;
  return result;
}

int setSubstitutionSystemCreate(WolframLibraryData libData, mint argc, MArgument* argv, MArgument) {
  if (argc != 6) return LIBRARY_FUNCTION_ERROR;
  try {
    const auto systemIterator = setSubstitutionSystems_.find(MArgument_getInteger(argv[0]));
    if (systemIterator == setSubstitutionSystems_.end()) return LIBRARY_FUNCTION_ERROR;
    const auto countsTensor = MArgument_getMTensor(argv[1]);
    const mint* counts = libData->MTensor_getIntegerData(countsTensor);
    const mint patternsCount = libData->MTensor_getFlattenedLength(countsTensor);
    std::vector<size_t> patternVariableCounts;
    std::transform(
        counts, counts + patternsCount, std::back_inserter(patternVariableCounts), checkedCast<size_t, mint>);
    const auto initialTokens =
        getPatternMatches(libData, MArgument_getMTensor(argv[3]), patternVariableCounts, MArgument_getInteger(argv[2]));
    const auto limits = MArgument_getMTensor(argv[4]);
    const auto orderingSpec = getOrderingSpec(libData, MArgument_getMTensor(argv[5]));
    SetSubstitutionSystem system(patternVariableCounts,
                                 initialTokens,
                                 {getLimit(libData, limits, 0), getLimit(libData, limits, 1)},
                                 orderingSpec);
    systemIterator->second = std::make_unique<DrivenSetSubstitutionSystem>(
        DrivenSetSubstitutionSystem{patternVariableCounts, std::move(system), std::nullopt});
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }
  return LIBRARY_NO_ERROR;
}

int setSubstitutionSystemAddRule(WolframLibraryData libData, mint argc, MArgument* argv, MArgument) {
  return withSetSubstitutionSystem(argc, 3, argv, [&](DrivenSetSubstitutionSystem* driven) {
    std::vector<TokenMatcher::RuleInput> inputs;
    for (const auto& patternAndVariables : getHypergraph(libData, MArgument_getMTensor(argv[2]))) {
      if (patternAndVariables.empty()) throw LIBRARY_FUNCTION_ERROR;
      auto& input = inputs.emplace_back(TokenMatcher::RuleInput{checkedCast<PatternID>(patternAndVariables[0]), {}});
      for (size_t i = 1; i < patternAndVariables.size(); ++i) {
        input.variables.push_back(checkedCast<int>(patternAndVariables[i]));
      }
    }
    driven->system.addRule(checkedCast<RuleID>(MArgument_getInteger(argv[1])), inputs);
  });
}

int setSubstitutionSystemNextMatch(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  return withSetSubstitutionSystem(argc, 1, argv, [&](DrivenSetSubstitutionSystem* driven) {
    driven->match.reset();  // in case nextMatch is aborted
    driven->match = driven->system.nextMatch(shouldAbort(libData));
    std::vector<mint> numbers;
    if (driven->match) {
      numbers = {driven->match->rule, driven->system.canOutputsBeInputs(*driven->match) ? 1 : 0};
      numbers.insert(numbers.end(), driven->match->inputTokens.begin(), driven->match->inputTokens.end());
    }
    const mint dimensions[1] = {static_cast<mint>(numbers.size())};
    MTensor tensor;
    if (libData->MTensor_new(MType_Integer, 1, dimensions, &tensor) != LIBRARY_NO_ERROR) throw LIBRARY_FUNCTION_ERROR;
    std::copy(numbers.begin(), numbers.end(), libData->MTensor_getIntegerData(tensor));
    MArgument_setMTensor(result, tensor);
  });
}

int setSubstitutionSystemAddEvent(WolframLibraryData libData, mint argc, MArgument* argv, MArgument) {
  return withSetSubstitutionSystem(argc, 3, argv, [&](DrivenSetSubstitutionSystem* driven) {
    if (!driven->match) throw LIBRARY_FUNCTION_ERROR;
    const auto outputsCount = MArgument_getInteger(argv[1]);
    if (outputsCount < 0) throw LIBRARY_FUNCTION_ERROR;
    if (driven->system.canOutputsBeInputs(*driven->match)) {
      driven->system.addEvent(
          *driven->match,
          getPatternMatches(libData, MArgument_getMTensor(argv[2]), driven->patternVariableCounts, outputsCount));
    } else {
      driven->system.addEvent(*driven->match, std::vector<SetSubstitutionSystem::PatternMatchesPtr>(outputsCount));
    }
  });
}

int setSubstitutionSystemDeleteMatch([[maybe_unused]] WolframLibraryData libData,
                                     mint argc,
                                     MArgument* argv,
                                     MArgument) {
  return withSetSubstitutionSystem(argc, 1, argv, [](DrivenSetSubstitutionSystem* driven) {
    if (!driven->match) throw LIBRARY_FUNCTION_ERROR;
    driven->system.deleteMatch(*driven->match);
    driven->match.reset();
  });
}

int setSubstitutionSystemEvolution(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  return withSetSubstitutionSystem(argc, 1, argv, [&](DrivenSetSubstitutionSystem* driven) {
    const auto& graph = driven->system.tokenEventGraph();
    MArgument_setMTensor(result, putEvolution(std::vector<AtomsVector>(graph.tokenCount()), graph.events(), libData));
  });
}
}  // namespace
}  // namespace SetReplace

EXTERN_C mint WolframLibrary_getVersion() { return WolframLibraryVersion; }

EXTERN_C int WolframLibrary_initialize(WolframLibraryData libData) {
  const int error = (*libData->registerLibraryExpressionManager)(
      "SetReplace", SetReplace::hypergraphSubstitutionSystemManageInstance);
  if (error != LIBRARY_NO_ERROR) return error;
  return (*libData->registerLibraryExpressionManager)("SetReplaceSetSubstitutionSystem",
                                                      SetReplace::setSubstitutionSystemManageInstance);
}

EXTERN_C void WolframLibrary_uninitialize(WolframLibraryData libData) {
  (*libData->unregisterLibraryExpressionManager)("SetReplace");
  (*libData->unregisterLibraryExpressionManager)("SetReplaceSetSubstitutionSystem");
}

EXTERN_C int hypergraphSubstitutionSystemCreate(WolframLibraryData libData,
                                                mint argc,
                                                MArgument* argv,
                                                MArgument result) {
  return SetReplace::hypergraphSubstitutionSystemCreate(libData, argc, argv, result);
}

EXTERN_C int hypergraphSubstitutionSystemReplace(WolframLibraryData libData,
                                                 mint argc,
                                                 MArgument* argv,
                                                 MArgument result) {
  return SetReplace::hypergraphSubstitutionSystemReplace(libData, argc, argv, result);
}

EXTERN_C int hypergraphSubstitutionSystemTokens(WolframLibraryData libData,
                                                mint argc,
                                                MArgument* argv,
                                                MArgument result) {
  return SetReplace::hypergraphSubstitutionSystemTokens(libData, argc, argv, result);
}

EXTERN_C int hypergraphSubstitutionSystemEvents(WolframLibraryData libData,
                                                mint argc,
                                                MArgument* argv,
                                                MArgument result) {
  return SetReplace::hypergraphSubstitutionSystemEvents(libData, argc, argv, result);
}

EXTERN_C int hypergraphSubstitutionSystemMaxCompleteGeneration(WolframLibraryData libData,
                                                               mint argc,
                                                               MArgument* argv,
                                                               MArgument result) {
  return SetReplace::hypergraphSubstitutionSystemMaxCompleteGeneration(libData, argc, argv, result);
}

EXTERN_C int hypergraphSubstitutionSystemTerminationReason(WolframLibraryData libData,
                                                           mint argc,
                                                           MArgument* argv,
                                                           MArgument result) {
  return SetReplace::hypergraphSubstitutionSystemTerminationReason(libData, argc, argv, result);
}

EXTERN_C int hypergraphEvolve(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  return SetReplace::hypergraphEvolve(libData, argc, argv, result);
}

EXTERN_C int setSubstitutionSystemCreate(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  return SetReplace::setSubstitutionSystemCreate(libData, argc, argv, result);
}

EXTERN_C int setSubstitutionSystemAddRule(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  return SetReplace::setSubstitutionSystemAddRule(libData, argc, argv, result);
}

EXTERN_C int setSubstitutionSystemNextMatch(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  return SetReplace::setSubstitutionSystemNextMatch(libData, argc, argv, result);
}

EXTERN_C int setSubstitutionSystemAddEvent(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  return SetReplace::setSubstitutionSystemAddEvent(libData, argc, argv, result);
}

EXTERN_C int setSubstitutionSystemDeleteMatch(WolframLibraryData libData,
                                              mint argc,
                                              MArgument* argv,
                                              MArgument result) {
  return SetReplace::setSubstitutionSystemDeleteMatch(libData, argc, argv, result);
}

EXTERN_C int setSubstitutionSystemEvolution(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result) {
  return SetReplace::setSubstitutionSystemEvolution(libData, argc, argv, result);
}
