#!/usr/bin/env bash
# Verifies REF's cosign signature and SLSA provenance against the calling repository's identity.
# Retried up to 5 times (2s doubling): the registry's referrers index can lag the writes before it.
set -euo pipefail

: "${REF:?REF is required}"

# shellcheck source=scripts/lib/retry.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/retry.sh"

ID=(--certificate-identity-regexp "^${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/"
    --certificate-oidc-issuer "https://token.actions.githubusercontent.com")
retry cosign verify "${ID[@]}" "$REF" > /dev/null
retry cosign verify-attestation --type slsaprovenance1 "${ID[@]}" "$REF" > /dev/null
echo "Verified signature and SLSA provenance on ${REF}"
