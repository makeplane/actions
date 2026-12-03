#!/usr/bin/env bash
# For each linux platform of IMAGE (tag or digest): Syft SBOM, signed cosign attestation, verify.
# Env: IMAGE (required), TAG or DIGEST, FORMAT (spdx-json|cyclonedx-json), OUT_DIR (required).
set -euo pipefail
# shellcheck source=scripts/lib/retry.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/retry.sh"

: "${IMAGE:?IMAGE is required}"
: "${OUT_DIR:?OUT_DIR is required}"
FORMAT="${FORMAT:-spdx-json}"
case "$FORMAT" in
  spdx-json) TYPE=spdxjson; EXT=spdx.json ;;
  cyclonedx-json) TYPE=cyclonedx; EXT=cdx.json ;;
  *) echo "sbom-attest: unknown format '${FORMAT}'" >&2; exit 1 ;;
esac

if [ -n "${DIGEST:-}" ]; then SRC="${IMAGE}@${DIGEST}"; LABEL="${DIGEST#sha256:}"; LABEL="${LABEL:0:12}"
elif [ -n "${TAG:-}" ]; then SRC="${IMAGE}:${TAG}"; LABEL="$TAG"
else echo "sbom-attest: set either digest or tag" >&2; exit 1
fi

# "<arch> <digest>" per linux platform; a single-platform tag is a plain manifest with one arch.
raw=$(docker buildx imagetools inspect "$SRC" --raw)
if jq -e 'has("manifests")' <<<"$raw" > /dev/null; then
  platforms=$(jq -r '.manifests[] | select(.platform.os == "linux") | "\(.platform.architecture) \(.digest)"' <<<"$raw")
else
  arch=$(docker buildx imagetools inspect "$SRC" --format '{{json .Image}}' | jq -r '.architecture')
  digest=$(docker buildx imagetools inspect "$SRC" --format '{{json .Manifest}}' | jq -r '.digest')
  platforms="${arch} ${digest}"
fi
[ -n "$platforms" ] || { echo "sbom-attest: no linux platforms in ${SRC}" >&2; exit 1; }

mkdir -p "$OUT_DIR"
ID=(--certificate-identity-regexp "^${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/"
    --certificate-oidc-issuer "https://token.actions.githubusercontent.com")
while read -r arch digest; do
  ref="${IMAGE}@${digest}"
  out="${OUT_DIR}/sbom-${IMAGE##*/}-${LABEL}-${arch}.${EXT}"
  echo "SBOM for ${ref} (${arch})"
  syft "registry:${ref}" --output "${FORMAT}=${out}"
  cosign attest --yes --type "$TYPE" --predicate "$out" "$ref"
  retry cosign verify-attestation --type "$TYPE" "${ID[@]}" "$ref" > /dev/null
  echo "Verified ${TYPE} SBOM on ${ref}"
done <<<"$platforms"
