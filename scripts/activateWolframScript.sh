#!/usr/bin/env bash
set -o pipefail

# Activates the Wolfram Engine with the CI account. Activation sometimes fails for a while, so retry with increasing
# waits, and after each failure print whether the Wolfram services respond, to tell what went wrong.
# Don't trace this script with set -x, as it would print the credentials.

# Keep the worst case to about 6 minutes, as every parallel node waits and keeps its machine busy. When the Wolfram
# servers are unreachable, an attempt itself takes about a minute, hence only a few attempts.
attempts=3
firstDelay=40 # seconds, doubled after each failed attempt: 40 + 80 s in total
nodeStagger=5 # seconds per parallel CI node

# The URLs that wolframscript uses, rather than the home pages, which answered normally while sign-in failed on
# December 3-4, 2026. wolframscript reports an error answer from sign-in as "Could not connect to
# https://www.wolframcloud.com/", which names the wrong server (a weed in wolframscript). The checks send no
# credentials, so a working service answers at once with a redirect or an error status (302 for activation keys).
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
    addresses=$(timeout 10 getent ahosts "${host}" | awk '{print $1}' | sort -u | paste -sd ' ' -)
    echo "  ${host} resolves to: ${addresses:-nothing}"
    if command -v curl >/dev/null; then
      curl -sS -o /dev/null --max-time 5 -w 'HTTP status %{http_code} after %{time_total} s\n' \
        "${url}" 2>&1 | sed "s|^|  ${url}: |"
    fi
  done
}

# Stagger the parallel nodes, in case simultaneous activations of one account fail.
stagger=$((${CIRCLE_NODE_INDEX:-0} * nodeStagger))
if [[ ${stagger} -gt 0 ]]; then
  echo "Waiting ${stagger} s to stagger the parallel nodes..."
  sleep "${stagger}"
fi

delay=${firstDelay}
for ((attempt = 1; attempt <= attempts; attempt++)); do
  now=$(date -u "+%Y-%m-%d %H:%M:%S UTC")
  echo "Attempt ${attempt} of ${attempts} at ${now}..."
  if wolframscript -authenticate "${WOLFRAM_ID}" "${WOLFRAM_PASSWORD}" && wolframscript -activate; then
    echo "Activation succeeded on attempt ${attempt}."
    exit 0
  fi

  echo "Attempt ${attempt} failed. Network diagnostics, without credentials:"
  printNetworkDiagnostics
  if [[ ${attempt} -lt ${attempts} ]]; then
    echo "Waiting ${delay} s before the next attempt..."
    sleep "${delay}"
    delay=$((delay * 2))
  fi
done

echo "Activation failed after ${attempts} attempts."
exit 1
