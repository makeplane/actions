#!/usr/bin/env bash
# Resolves the image to sign to <image>@<digest> and writes digest and ref to GITHUB_OUTPUT.
# Env: IMAGE (required), DIGEST or TAG. A tag is cross-checked against the raw manifest bytes.
set -euo pipefail

: "${IMAGE:?IMAGE is required}"
DIGEST="${DIGEST:-}"
TAG="${TAG:-}"

if [ -z "$DIGEST" ]; then
  if [ -z "$TAG" ]; then
    echo "sign-attest: set either digest or tag" >&2
    exit 1
  fi
  DIGEST=$(docker buildx imagetools inspect "${IMAGE}:${TAG}" --format '{{json .Manifest}}' | jq -r '.digest')
  # A manifest's digest is the sha256 of its raw bytes; disagreeing means a lookup went wrong.
  RAW="sha256:$(docker buildx imagetools inspect "${IMAGE}:${TAG}" --raw | sha256sum | cut -d' ' -f1)"
  if [ "$DIGEST" != "$RAW" ]; then
    echo "sign-attest: digest mismatch for ${IMAGE}:${TAG}: ${DIGEST} vs raw ${RAW}" >&2
    exit 1
  fi
fi

case "$DIGEST" in
  sha256:*) ;;
  *) echo "sign-attest: not a sha256 digest: '${DIGEST}'" >&2; exit 1 ;;
esac

echo "digest=${DIGEST}" >> "$GITHUB_OUTPUT"
echo "ref=${IMAGE}@${DIGEST}" >> "$GITHUB_OUTPUT"
echo "Signing ${IMAGE}@${DIGEST}"
