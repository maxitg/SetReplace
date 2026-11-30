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
  class AtomsVectorHasher {
   public:
    size_t operator()(const AtomsVector& atoms) const {
      size_t result = 0;
      for (const auto atom : atoms) {
        result ^= std::hash<Atom>()(atom) + 0x9e3779b9 + (result << 6) + (result >> 2);
      }
      return result;
    }
  };

  const GetAtomsVectorFunc getAtomsVector_;
  // index_[atom][position] is the set of tokens that have atom at that position
  std::unordered_map<Atom, std::vector<std::unordered_set<TokenID>>> index_;
  // contentsIndex_[atoms] is the set of tokens that consist of exactly these atoms
  std::unordered_map<AtomsVector, std::unordered_set<TokenID>, AtomsVectorHasher> contentsIndex_;
  const std::unordered_set<TokenID> emptyTokenSet_;

 public:
  explicit Implementation(GetAtomsVectorFunc getAtomsVector) : getAtomsVector_(std::move(getAtomsVector)) {}

  void removeTokens(const std::vector<TokenID>& tokenIDs) {
    for (const auto& tokenID : tokenIDs) {
      const auto& atoms = getAtomsVector_(tokenID);
      const auto contentsIterator = contentsIndex_.find(atoms);
      if (contentsIterator != contentsIndex_.end()) {
        contentsIterator->second.erase(tokenID);
        if (contentsIterator->second.empty()) contentsIndex_.erase(contentsIterator);
      }
      for (size_t position = 0; position < atoms.size(); ++position) {
        const auto atomIterator = index_.find(atoms[position]);
        if (atomIterator == index_.end() || position >= atomIterator->second.size()) continue;
        auto& tokenSetsByPosition = atomIterator->second;
        tokenSetsByPosition[position].erase(tokenID);
        if (std::all_of(tokenSetsByPosition.begin(), tokenSetsByPosition.end(), [](const auto& tokenSet) {
              return tokenSet.empty();
            })) {
          index_.erase(atomIterator);
        }
      }
    }
  }

  void addTokens(const std::vector<TokenID>& tokenIDs) {
    for (const auto& tokenID : tokenIDs) {
      const auto& atoms = getAtomsVector_(tokenID);
      contentsIndex_[atoms].insert(tokenID);
      for (size_t position = 0; position < atoms.size(); ++position) {
        auto& tokenSetsByPosition = index_[atoms[position]];
        if (tokenSetsByPosition.size() <= position) tokenSetsByPosition.resize(position + 1);
        tokenSetsByPosition[position].insert(tokenID);
      }
    }
  }

  const std::unordered_set<TokenID>& tokensWithAtomAtPosition(const Atom atom, const size_t position) const {
    const auto atomIterator = index_.find(atom);
    if (atomIterator == index_.end() || position >= atomIterator->second.size()) return emptyTokenSet_;
    return atomIterator->second[position];
  }

  const std::unordered_set<TokenID>& tokensWithAtoms(const AtomsVector& atoms) const {
    const auto contentsIterator = contentsIndex_.find(atoms);
    return contentsIterator != contentsIndex_.end() ? contentsIterator->second : emptyTokenSet_;
  }
};

AtomsIndex::AtomsIndex(const GetAtomsVectorFunc& getAtomsVector)
    : implementation_(std::make_shared<Implementation>(getAtomsVector)) {}

void AtomsIndex::removeTokens(const std::vector<TokenID>& tokenIDs) { implementation_->removeTokens(tokenIDs); }

void AtomsIndex::addTokens(const std::vector<TokenID>& tokenIDs) { implementation_->addTokens(tokenIDs); }

const std::unordered_set<TokenID>& AtomsIndex::tokensWithAtomAtPosition(const Atom atom, const size_t position) const {
  return implementation_->tokensWithAtomAtPosition(atom, position);
}

const std::unordered_set<TokenID>& AtomsIndex::tokensWithAtoms(const AtomsVector& atoms) const {
  return implementation_->tokensWithAtoms(atoms);
}
}  // namespace SetReplace
