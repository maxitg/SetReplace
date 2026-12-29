#!/usr/bin/env bash
set -eo pipefail

if [[ ${CIRCLE_NODE_TOTAL} -ne 4 ]]; then
  echo "The tests are split between 4 containers, but there are ${CIRCLE_NODE_TOTAL}."
  exit 1
fi

# hypergraphMatching takes more than half of the total time, so every container runs a part of it. The parts are chosen
# so that all containers finish at about the same time. Together, they must cover all twelfths.
case ${CIRCLE_NODE_INDEX} in
0) hypergraphMatchingPart=1-3/12 ;; # smaller, as this container also runs the performance test
1) hypergraphMatchingPart=4-5/12 ;;
2) hypergraphMatchingPart=6-10/12 ;;
3) hypergraphMatchingPart=11-12/12 ;;
*)
  echo "There are no tests for container ${CIRCLE_NODE_INDEX}."
  exit 1
  ;;
esac

if [[ ${CIRCLE_NODE_INDEX} -eq 2 ]]; then
  testsToRun=()
elif [[ ${CIRCLE_NODE_INDEX} -eq 3 ]]; then
  testsToRun=(WolframModel)
else
  testsToSplit=$(circleci tests glob "Tests/*.wlt" |
    sed "/Tests\/performance.wlt/d" |
    sed "/Tests\/hypergraphMatching.wlt/d" |
    sed "/Tests\/WolframModel.wlt/d" |
    circleci tests split --total=2 --split-by=filesize |
    sed "s/\.wlt//" |
    sed "s/Tests\///")
  mapfile -t testsToRun <<<"${testsToSplit}"
fi

testsToRun+=("hypergraphMatching:${hypergraphMatchingPart}")

rm -f exit_status.txt
STATUS_FILE=1 ./test.wls -lip "${testsToRun[@]}"
[[ -f exit_status.txt && $(<exit_status.txt) == "0" ]]
