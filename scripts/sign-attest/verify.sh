#!/usr/bin/env bash
# Verifies REF's cosign signature and SLSA provenance against the calling repository's identity.
# Retried up to 5 times (2s doubling): the registry's referrers index can lag the writes before it.
set -euo pipefail

: "${REF:?REF is required}"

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

ID=(--certificate-identity-regexp "^${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/"
    --certificate-oidc-issuer "https://token.actions.githubusercontent.com")
retry cosign verify "${ID[@]}" "$REF" > /dev/null
retry cosign verify-attestation --type slsaprovenance1 "${ID[@]}" "$REF" > /dev/null
echo "Verified signature and SLSA provenance on ${REF}"
