#!/usr/bin/env bash

# Activates the Wolfram Engine with an activation key from WOLFRAM_ACTIVATION_KEYS, separated by spaces. Each image
# version has its own machine ID, and a key may already be tied to another one, so try the keys in turn.
# Activation is flaky, so try up to 3 times. Don't trace this script with set -x, as it would print the keys.

read -r -a keys <<<"${WOLFRAM_ACTIVATION_KEYS}"
if [[ ${#keys[@]} -eq 0 ]]; then
  echo "WOLFRAM_ACTIVATION_KEYS must be set."
  exit 1
fi

for attempt in 1 2 3; do
  for ((i = 0; i < ${#keys[@]}; i++)); do
    echo "Attempt ${attempt}, key $((i + 1)) of ${#keys[@]}..."
    if WolframKernel -activate "${keys[i]}"; then
      echo "Activation succeeded."
      exit 0
    fi
  done

  # A working activation server answers this dummy request at once with HTTP 403 and "Cannot use this service".
  echo "Activation failed on attempt ${attempt}. The activation server answers:"
  curl -sS --max-time 10 -w '\nHTTP %{http_code} after %{time_total} s\n' \
    'https://user.wolfram.com/services/1.0/password?actkey=0'
  if [[ ${attempt} -lt 3 ]]; then
    sleep 5
  fi
done

echo "Activation failed after 3 attempts."
exit 1
