#!/usr/bin/env bash
# retry <cmd...>: run a command up to 5 times, waiting 2s, 4s, 8s, 16s between tries.
# Sourced by the sign-attest and sbom-attest scripts, so both retry the same way.
retry() {
  local attempt=1 delay=2
  until "$@"; do
    if [ "$attempt" -ge 5 ]; then
      echo "still failing after 5 attempts: $*" >&2
      return 1
    fi
    echo "attempt ${attempt} failed, retrying in ${delay}s" >&2
    sleep "$delay"
    attempt=$((attempt + 1))
    delay=$((delay * 2))
  done
}
