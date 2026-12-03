#!/usr/bin/env bash
# Writes an SLSA v1.0 provenance predicate for REF to $RUNNER_TEMP/provenance.json.
# Env: REF (required), EXTERNAL and INTERNAL (JSON objects, optional), BUILDER_ID (optional).
set -euo pipefail

: "${REF:?REF is required}"
EXTERNAL="${EXTERNAL:-}"
INTERNAL="${INTERNAL:-}"
[ -n "$INTERNAL" ] || INTERNAL='{}'

# GITHUB_WORKFLOW_REF is <owner>/<repo>/<path>@<ref>; '%%@*' and '#*@' keep a ref containing '@' intact.
WORKFLOW_PATH="${GITHUB_WORKFLOW_REF%%@*}"
WORKFLOW_PATH="${WORKFLOW_PATH#"${GITHUB_REPOSITORY}/"}"
WORKFLOW_REF="${GITHUB_WORKFLOW_REF#*@}"
BUILDER_ID="${BUILDER_ID:-${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/${WORKFLOW_PATH}@${WORKFLOW_REF}}"

if [ -z "$EXTERNAL" ]; then
  EXTERNAL=$(jq -c '.inputs // {}' "$GITHUB_EVENT_PATH")
fi
jq -e 'type == "object"' <<<"$EXTERNAL" > /dev/null || { echo "sign-attest: external-parameters is not a JSON object" >&2; exit 1; }
jq -e 'type == "object"' <<<"$INTERNAL" > /dev/null || { echo "sign-attest: internal-parameters is not a JSON object" >&2; exit 1; }

jq -n \
  --arg repo "${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}" \
  --arg ref "$GITHUB_REF" \
  --arg sha "$GITHUB_SHA" \
  --arg run_id "$GITHUB_RUN_ID" \
  --arg attempt "$GITHUB_RUN_ATTEMPT" \
  --arg event "$GITHUB_EVENT_NAME" \
  --arg repo_id "$GITHUB_REPOSITORY_ID" \
  --arg owner_id "$GITHUB_REPOSITORY_OWNER_ID" \
  --arg workflow_ref "$GITHUB_WORKFLOW_REF" \
  --arg workflow_path "$WORKFLOW_PATH" \
  --arg workflow_only_ref "$WORKFLOW_REF" \
  --arg builder_id "$BUILDER_ID" \
  --arg image_ref "$REF" \
  --arg started "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --argjson external "$EXTERNAL" \
  --argjson internal "$INTERNAL" \
  '{
    buildDefinition: {
      buildType: "https://actions.github.io/buildtypes/workflow/v1",
      externalParameters: {
        workflow: { ref: $workflow_only_ref, repository: $repo, path: $workflow_path },
        inputs: $external
      },
      internalParameters: {
        github: {
          event_name: $event,
          repository_id: $repo_id,
          repository_owner_id: $owner_id,
          workflow_ref: $workflow_ref
        },
        build: ($internal + { image: $image_ref })
      },
      resolvedDependencies: [
        { uri: ("git+" + $repo + "@" + $ref), digest: { gitCommit: $sha } }
      ]
    },
    runDetails: {
      builder: { id: $builder_id },
      metadata: {
        invocationId: ($repo + "/actions/runs/" + $run_id + "/attempts/" + $attempt),
        startedOn: $started
      }
    }
  }' > "${RUNNER_TEMP}/provenance.json"
jq -e . "${RUNNER_TEMP}/provenance.json" > /dev/null
