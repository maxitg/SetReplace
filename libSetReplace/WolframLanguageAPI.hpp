// Library definition for Wolfram LibraryLink

#ifndef LIBSETREPLACE_WOLFRAMLANGUAGEAPI_HPP_
#define LIBSETREPLACE_WOLFRAMLANGUAGEAPI_HPP_

// To update, copy the headers in WolframHeaders from SystemFiles/IncludeFiles/C in $InstallationDirectory of the
// Wolfram Language version in PacletInfo.m. Newer headers can declare functions that this version doesn't have.
#include "WolframHeaders/WolframLibrary.h"

EXTERN_C DLLEXPORT mint WolframLibrary_getVersion();

EXTERN_C DLLEXPORT int WolframLibrary_initialize(WolframLibraryData libData);

EXTERN_C DLLEXPORT void WolframLibrary_uninitialize(WolframLibraryData libData);

/** @brief Creates a new hypergraph substitution system.
 */
EXTERN_C DLLEXPORT int hypergraphSubstitutionSystemCreate(WolframLibraryData libData,
                                                          mint argc,
                                                          MArgument* argv,
                                                          MArgument result);

/** @brief Performs a specified number of replacements, but does not return anything.
 */
EXTERN_C DLLEXPORT int hypergraphSubstitutionSystemReplace(WolframLibraryData libData,
                                                           mint argc,
                                                           MArgument* argv,
                                                           MArgument result);

/** @brief Returns a list of tokens for a specified hypergraph substitution system pointer.
 */
EXTERN_C DLLEXPORT int hypergraphSubstitutionSystemTokens(WolframLibraryData libData,
                                                          mint argc,
                                                          MArgument* argv,
                                                          MArgument result);

/** @brief Returns the list of events for a specified hypergraph substitution system pointer.
 */
EXTERN_C DLLEXPORT int hypergraphSubstitutionSystemEvents(WolframLibraryData libData,
                                                          mint argc,
                                                          MArgument* argv,
                                                          MArgument result);

/** @brief Returns the largest generation that has both been reached, and has no matches that would produce tokens
 * with that or lower generation.
 * @details Is abortable, in which case returns LIBRARY_FUNCTION_ERROR.
 */
EXTERN_C DLLEXPORT int hypergraphSubstitutionSystemMaxCompleteGeneration(WolframLibraryData libData,
                                                                         mint argc,
                                                                         MArgument* argv,
                                                                         MArgument result);

/** @brief Returns a number corresponding to the termination reason.
 */
EXTERN_C DLLEXPORT int hypergraphSubstitutionSystemTerminationReason(WolframLibraryData libData,
                                                                     mint argc,
                                                                     MArgument* argv,
                                                                     MArgument result);

/** @brief Evolves a hypergraph with HypergraphEvolution, and returns all of its tokens and events.
 * @details The arguments are rules, initial tokens, {maxGeneration, maxDestroyerEvents, maxEvents}, and the ordering
 * spec. The result is a flat list with numbers of tokens and events, numbers of atoms in each token, rules,
 * generations, numbers of inputs and numbers of outputs of each event, atoms of all tokens, and inputs of all events.
 * The outputs are not included because they are always the next tokens. An error is returned if it is aborted.
 */
EXTERN_C DLLEXPORT int hypergraphEvolve(WolframLibraryData libData, mint argc, MArgument* argv, MArgument result);

/** @brief Creates a system for which Wolfram Language determines the outputs of events.
 * @details The arguments are the ID, numbers of variables in each of the patterns, number of initial tokens, their
 * pattern matches, {maxGeneration, maxDestroyerEvents, 1 if inputs should be spacelike and 0 otherwise}, and the
 * ordering spec. For each token and pattern, there is a number of ways to match it, which is followed by values of all
 * variables for each of them.
 */
EXTERN_C DLLEXPORT int setSubstitutionSystemCreate(WolframLibraryData libData,
                                                   mint argc,
                                                   MArgument* argv,
                                                   MArgument result);

/** @brief Adds a rule. The arguments are the ID of the system, the ID of the rule, and {pattern, variables...} for
 * each of the inputs in the same format as hypergraphs.
 */
EXTERN_C DLLEXPORT int setSubstitutionSystemAddRule(WolframLibraryData libData,
                                                    mint argc,
                                                    MArgument* argv,
                                                    MArgument result);

/** @brief Returns {rule, 1 if the outputs can be inputs and 0 otherwise, input tokens...} for the next match, or an
 * empty list if there are no matches. This is the match for all functions below.
 */
EXTERN_C DLLEXPORT int setSubstitutionSystemNextMatch(WolframLibraryData libData,
                                                      mint argc,
                                                      MArgument* argv,
                                                      MArgument result);

/** @brief Adds an event for the match. The arguments are the ID, the number of outputs, and their pattern matches,
 * which are ignored if the outputs cannot be inputs.
 */
EXTERN_C DLLEXPORT int setSubstitutionSystemAddEvent(WolframLibraryData libData,
                                                     mint argc,
                                                     MArgument* argv,
                                                     MArgument result);

/** @brief Deletes the match, so that it is never returned again.
 */
EXTERN_C DLLEXPORT int setSubstitutionSystemDeleteMatch(WolframLibraryData libData,
                                                        mint argc,
                                                        MArgument* argv,
                                                        MArgument result);

/** @brief Returns all tokens and events in the same format as hypergraphEvolve. Tokens have no atoms.
 */
EXTERN_C DLLEXPORT int setSubstitutionSystemEvolution(WolframLibraryData libData,
                                                      mint argc,
                                                      MArgument* argv,
                                                      MArgument result);

#endif  // LIBSETREPLACE_WOLFRAMLANGUAGEAPI_HPP_
