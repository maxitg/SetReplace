#ifndef LIBSETREPLACE_ORDERINGSPEC_HPP_
#define LIBSETREPLACE_ORDERINGSPEC_HPP_

#include <utility>
#include <vector>

namespace SetReplace {
/** @brief All possible functions available to sort matches.
 *
 * If adding additional values, preserve First and Last, as these are used for valid enum checking.
 */
enum class OrderingFunction {
  First = 0,
  SortedInputTokenIndices = First,
  ReverseSortedInputTokenIndices = 1,
  InputTokenIndices = 2,
  RuleIndex = 3,
  Any = 4,
  InputCount = 5,
  Last = 6
};

/** @brief Whether to sort in normal or reverse order.
 *
 * If adding additional values, preserve First and Last, as these are used for valid enum checking.
 */
enum class OrderingDirection { First = 0, Normal = First, Reverse = 1, Last = 2 };

/** @brief Full specification for the sequence of ordering functions.
 */
using OrderingSpec = std::vector<std::pair<OrderingFunction, OrderingDirection>>;

/** @brief Type of the error thrown by validateOrderingSpec.
 */
enum class OrderingSpecError { InvalidFunction, InvalidDirection };

/** @brief Throws OrderingSpecError if any of the values are not valid, as they can be converted from any integers.
 */
inline void validateOrderingSpec(const OrderingSpec& orderingSpec) {
  for (const auto& [function, direction] : orderingSpec) {
    if (function < OrderingFunction::First || function >= OrderingFunction::Last) {
      throw OrderingSpecError::InvalidFunction;
    } else if (direction < OrderingDirection::First || direction >= OrderingDirection::Last) {
      throw OrderingSpecError::InvalidDirection;
    }
  }
}
}  // namespace SetReplace

#endif  // LIBSETREPLACE_ORDERINGSPEC_HPP_
