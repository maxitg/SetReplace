#include "TokenEventGraph.hpp"

#include <gtest/gtest.h>

#include <vector>

namespace SetReplace {
// Two alternative branches make tokens 7 and 8 from token 0, each with two events, and use tokens 1 and 2 on the way:
// 0 -> {3, 4}, 3 -> 7, {4, 2} -> 8, and 0 -> {5, 6}, {5, 1} -> 7, 6 -> 8. Another event makes 9 from {1, 2}.
TokenEventGraph alternativeBranchesGraph() {
  TokenEventGraph graph(3, TokenEventGraph::SeparationTrackingMethod::DestroyerChoices);
  EXPECT_EQ(graph.addEvent(0, {0}, 2), (std::vector<TokenID>{3, 4}));
  EXPECT_EQ(graph.addEvent(1, {0}, 2), (std::vector<TokenID>{5, 6}));
  EXPECT_EQ(graph.addEvent(2, {3}, 1), (std::vector<TokenID>{7}));
  EXPECT_EQ(graph.addEvent(3, {4, 2}, 1), (std::vector<TokenID>{8}));
  return graph;
}

TEST(TokenEventGraph, alternativeCreators) {
  auto graph = alternativeBranchesGraph();
  EXPECT_TRUE(graph.hasUniqueHistory({7, 8}));
  EXPECT_EQ(graph.tokenSeparation(7, 6), SeparationType::Branchlike);
  EXPECT_FALSE(graph.canHappenTogether({3}, {5, 1}));
  EXPECT_TRUE(graph.canHappenTogether({3, 4}, {}));

  // The events are added before their outputs, so that their alternatives are known.
  EXPECT_TRUE(graph.addEvent(4, {5, 1}, 0).empty());
  EXPECT_FALSE(graph.canHappenTogether({3, 5}, {}));
  EXPECT_EQ(graph.setLastEventAlternativeOutputs({7}), (std::vector<TokenID>{7}));
  EXPECT_TRUE(graph.addEvent(5, {6}, 0).empty());
  EXPECT_FALSE(graph.canHappenTogether({4, 6}, {}));
  EXPECT_TRUE(graph.canHappenTogether({5, 6}, {}));
  EXPECT_EQ(graph.setLastEventAlternativeOutputs({8, -1}), (std::vector<TokenID>{8, 9}));
  EXPECT_EQ(graph.addEvent(6, {1, 2}, 1), (std::vector<TokenID>{10}));
  EXPECT_EQ(graph.tokenCount(), 11);
  EXPECT_EQ(graph.creatorEvents(7), (std::vector<EventID>{3, 5}));
  EXPECT_EQ(graph.creatorEvents(9), (std::vector<EventID>{6}));
  EXPECT_EQ(graph.events()[5].outputTokens, (std::vector<TokenID>{7}));
  EXPECT_EQ(graph.tokenGeneration(7), 2);

  EXPECT_FALSE(graph.hasUniqueHistory({7}));
  EXPECT_FALSE(graph.hasUniqueHistory({4, 8}));
  EXPECT_TRUE(graph.hasUniqueHistory({4, 6, 9, 10}));

  // Token 7 exists with the tokens of either branch, depending on its creator.
  EXPECT_EQ(graph.tokenSeparation(7, 4), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(7, 6), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(4, 6), SeparationType::Branchlike);
  EXPECT_FALSE(graph.canHappenTogether({}, {7, 4, 6}));
  EXPECT_NE(graph.tokenSeparation(7, 3), SeparationType::Spacelike);
  EXPECT_NE(graph.tokenSeparation(7, 5), SeparationType::Spacelike);
  EXPECT_NE(graph.tokenSeparation(7, 0), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(7, 7), SeparationType::Identical);

  // Token 9 is only made in the second branch, in which 7 destroys 1.
  EXPECT_EQ(graph.tokenSeparation(9, 7), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(9, 2), SeparationType::Spacelike);
  EXPECT_FALSE(graph.canHappenTogether({}, {9, 7, 1}));
  EXPECT_TRUE(graph.canHappenTogether({}, {9, 1}));
  EXPECT_NE(graph.tokenSeparation(9, 4), SeparationType::Spacelike);

  // Tokens that exist together in pairs do not always exist together: 7 and 8 need both events of one branch, 10 needs
  // tokens 1 and 2, the first branch destroys 2, and the second one destroys 1.
  EXPECT_EQ(graph.tokenSeparation(7, 8), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(7, 10), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(8, 10), SeparationType::Spacelike);
  EXPECT_FALSE(graph.canHappenTogether({}, {7, 8, 10}));
  EXPECT_TRUE(graph.canHappenTogether({}, {7, 8, 9}));

  EXPECT_FALSE(graph.canHappenTogether({3, 5}, {}));
  EXPECT_FALSE(graph.canHappenTogether({3, 6}, {}));
  EXPECT_FALSE(graph.canHappenTogether({4, 7}, {}));
  EXPECT_TRUE(graph.canHappenTogether({5, 6}, {}));
  EXPECT_TRUE(graph.canHappenTogether({3, 7}, {4}));

  // The events that follow the tokens with several creators have several histories as well.
  EXPECT_EQ(graph.addEvent(7, {7}, 1), (std::vector<TokenID>{11}));
  EXPECT_EQ(graph.addEvent(8, {7, 8}, 1), (std::vector<TokenID>{12}));
  EXPECT_FALSE(graph.hasUniqueHistory({11}));
  EXPECT_EQ(graph.tokenSeparation(11, 4), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(11, 6), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(11, 8), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(11, 10), SeparationType::Spacelike);
  EXPECT_FALSE(graph.canHappenTogether({}, {11, 8, 10}));
  EXPECT_NE(graph.tokenSeparation(11, 12), SeparationType::Spacelike);
  EXPECT_NE(graph.tokenSeparation(12, 10), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenSeparation(12, 9), SeparationType::Spacelike);
  EXPECT_NE(graph.tokenSeparation(12, 4), SeparationType::Spacelike);
  EXPECT_EQ(graph.tokenGeneration(12), 3);
}

TEST(TokenEventGraph, noSeparationTracking) {
  TokenEventGraph graph(2, TokenEventGraph::SeparationTrackingMethod::None);
  graph.addEvent(0, {0}, 1);
  EXPECT_EQ(graph.tokenSeparation(1, 2), SeparationType::Unknown);
  EXPECT_FALSE(graph.canHappenTogether({}, {1, 2}));
  EXPECT_TRUE(graph.hasUniqueHistory({1, 2}));
}
}  // namespace SetReplace
