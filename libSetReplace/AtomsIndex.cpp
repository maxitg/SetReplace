#include "AtomsIndex.hpp"

#include <algorithm>
#include <memory>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace SetReplace {
class AtomsIndex::Implementation {
 private:
  const GetAtomsVectorFunc getAtomsVector_;
  std::unordered_map<Atom, std::unordered_set<TokenID>> index_;

 public:
  explicit Implementation(GetAtomsVectorFunc getAtomsVector) : getAtomsVector_(std::move(getAtomsVector)) {}

  void removeTokens(const std::vector<TokenID>& tokenIDs) {
    // Erase each token from the sets of its own atoms only, so the cost does not depend on the atoms' degrees.
    for (const auto& token : tokenIDs) {
      for (const auto& atom : getAtomsVector_(token)) {
        const auto atomIterator = index_.find(atom);
        // If the token contains this atom more than once, an earlier iteration may have erased the entry already.
        if (atomIterator == index_.end()) continue;
        auto& atomTokenSet = atomIterator->second;
        atomTokenSet.erase(token);
        if (atomTokenSet.empty()) index_.erase(atomIterator);
      }
    }
  }

  void addTokens(const std::vector<TokenID>& tokenIDs) {
    for (const auto& tokenID : tokenIDs) {
      for (const auto& atom : getAtomsVector_(tokenID)) {
        index_[atom].insert(tokenID);
      }
    }
  }

  std::unordered_set<TokenID> tokensContainingAtom(const Atom atom) const {
    const auto resultIterator = index_.find(atom);
    return resultIterator != index_.end() ? resultIterator->second : std::unordered_set<TokenID>();
  }
};

AtomsIndex::AtomsIndex(const GetAtomsVectorFunc& getAtomsVector)
    : implementation_(std::make_shared<Implementation>(getAtomsVector)) {}

void AtomsIndex::removeTokens(const std::vector<TokenID>& tokenIDs) { implementation_->removeTokens(tokenIDs); }

void AtomsIndex::addTokens(const std::vector<TokenID>& tokenIDs) { implementation_->addTokens(tokenIDs); }

std::unordered_set<TokenID> AtomsIndex::tokensContainingAtom(const Atom atom) const {
  return implementation_->tokensContainingAtom(atom);
}
}  // namespace SetReplace
