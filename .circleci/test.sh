#!/usr/bin/env bash
set -eo pipefail

./.circleci/printRuntime.sh

if [[ ${CIRCLE_NODE_INDEX} -eq 2 ]]; then
  testsToRun=hypergraphMatching
elif [[ ${CIRCLE_NODE_INDEX} -eq 3 ]]; then
  testsToRun=WolframModel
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

rm -f exit_status.txt
STATUS_FILE=1 ./test.wls -lip "${testsToRun[@]}"
[[ -f exit_status.txt && $(<exit_status.txt) == "0" ]]
