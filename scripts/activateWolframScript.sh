#!/usr/bin/env bash
set -o pipefail

# Activates the Wolfram Engine with the CI account. Activation sometimes fails for a while, so retry after increasing
# waits, and after each failure print whether the Wolfram services respond, to tell what went wrong.
# Don't trace this script with set -x, as it would print the credentials.

# Keep a failing step to a few minutes, as every parallel node waits and keeps its machine busy. A working attempt takes
# a few seconds, but wolframscript can wait for minutes, so each attempt has a time limit. The first wait is short, as
# some failures pass on a retry a few seconds later, and the second is long, for failures that last a few minutes. With
# these values, a node fails within about 7 minutes, and within 6 minutes in a sign-in outage like the one on
# December 3-4, 2026.
delays=(10 120)     # seconds to wait after each failed attempt but the last
attemptTimeLimit=60 # seconds
nodeStagger=5       # seconds per parallel CI node
attempts=$((${#delays[@]} + 1))

# The Wolfram URLs that wolframscript uses, rather than the home pages, which answered normally while sign-in failed on
# December 3-4, 2026, when the sign-in URL answered HTTP 500 after 60 s. wolframscript reports an error answer from
# sign-in as "Could not connect to https://www.wolframcloud.com/", which names the wrong server (a weed in
# wolframscript). The checks send no credentials, so the activation-key URL normally redirects at once (302).
urlsToCheck=(
  https://user.wolfram.com/oauth/access_token                    # sign-in (-authenticate)
  https://www.wolframcloud.com/users/user-current/activationkeys # activation keys (-activate)
  https://github.com/                                            # the internet in general
)

# Fail at once without credentials, which retries can't fix.
if [[ -z ${WOLFRAM_ID} || -z ${WOLFRAM_PASSWORD} ]]; then
  echo "WOLFRAM_ID and WOLFRAM_PASSWORD must be set."
  exit 1
fi

printNetworkDiagnostics() {
  local url host addresses
  if ! command -v curl >/dev/null; then
    echo "  curl is not installed, so HTTPS is not checked."
  fi
  for url in "${urlsToCheck[@]}"; do
    host=${url#https://}
    host=${host%%/*}
    addresses=$(timeout 5 getent ahosts "${host}" | awk '{print $1}' | sort -u | paste -sd ' ' -)
    echo "  ${host} resolves to: ${addresses:-nothing}"
    if command -v curl >/dev/null; then
      curl -sS -o /dev/null --max-time 5 -w 'HTTP status %{http_code} after %{time_total} s\n' \
        "${url}" 2>&1 | sed "s|^|  ${url}: |"
    fi
  done
}

# Signs in and activates, within the time limit. At the limit, timeout sends KILL to the attempt's whole process group,
# as the kernel that wolframscript -activate starts keeps running after the default TERM (a weed in the kernel). KILL
# also stops timeout itself, and bash then prints a "Killed" line for it.
runAttempt() {
  # The inner shell expands the credentials from the environment, so that only wolframscript gets them as arguments.
  # shellcheck disable=SC2016
  timeout --signal=KILL "${attemptTimeLimit}" \
    bash -c 'wolframscript -authenticate "${WOLFRAM_ID}" "${WOLFRAM_PASSWORD}" && wolframscript -activate'
}

# Hundredths of a second since boot, for the time-limit check below. Unlike SECONDS, which counts whole seconds of the
# system clock, it is not up to a second off, and adjusting the clock during an attempt doesn't change it.
centiseconds() {
  local uptime
  read -r uptime _ </proc/uptime
  echo $((10#${uptime/./}))
}

# Stagger the parallel nodes, a precaution in case simultaneous activations of one account fail.
stagger=$((${CIRCLE_NODE_INDEX:-0} * nodeStagger))
if [[ ${stagger} -gt 0 ]]; then
  echo "Waiting ${stagger} s to stagger the parallel nodes..."
  sleep "${stagger}"
fi

for ((attempt = 1; attempt <= attempts; attempt++)); do
  now=$(date -u "+%Y-%m-%d %H:%M:%S UTC")
  echo "Attempt ${attempt} of ${attempts} at ${now}..."
  startCs=$(centiseconds)
  runAttempt
  status=$?
  elapsedCs=$(($(centiseconds) - startCs))
  if [[ ${status} -eq 0 ]]; then
    echo "Activation succeeded on attempt ${attempt}."
    exit 0
  fi

  # Status 137 (128 + KILL) also comes from other kills, so check the time as well.
  if [[ ${status} -eq 137 && ${elapsedCs} -ge $((attemptTimeLimit * 100)) ]]; then
    echo "Attempt ${attempt} reached its time limit of ${attemptTimeLimit} s. Network diagnostics, without credentials:"
  else
    echo "Attempt ${attempt} failed after $((elapsedCs / 100)) s. Network diagnostics, without credentials:"
  fi
  printNetworkDiagnostics
  if [[ ${attempt} -lt ${attempts} ]]; then
    delay=${delays[attempt - 1]}
    echo "Waiting ${delay} s before the next attempt..."
    sleep "${delay}"
  fi
done

echo "Activation failed after ${attempts} attempts."
exit 1
