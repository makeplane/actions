# SBOM Attest Image GitHub Action

Generates an SBOM with [Syft](https://github.com/anchore/syft) for every linux platform of a pushed
image, attaches each one to that platform's digest as a signed cosign attestation, and verifies it.
Use it after [`sign-attest`](../sign-attest) on a release.

### How it works

1. Lists the image's linux platforms: each entry of an index, or the one platform of a plain manifest.
2. For each platform, scans the image straight from the registry (`syft registry:<image>@<digest>`),
   so the job does not need to pull it first.
3. Attaches the SBOM with `cosign attest --type spdxjson` (or `cyclonedx`), signed keylessly as the
   calling workflow, and verifies it with retries for registry referrers-index lag.
4. Uploads the files as a workflow artifact, even if attesting failed.

The logic lives in [`scripts/sbom-attest/sbom.sh`](../scripts/sbom-attest/sbom.sh). Each attestation
is a permanent public Rekor entry, so run it on releases only.

### Requirements

- The job needs `permissions: id-token: write` and a registry login with push rights.
- `docker buildx` and `jq` must be available (they are on GitHub-hosted and Blacksmith Ubuntu runners).
- Memory grows with image size: very large images (several GB unpacked) need a bigger runner.

### Usage

```yaml
      - uses: makeplane/actions/sign-attest@v1.7.0
        with:
          image: makeplane/example
          digest: ${{ steps.build.outputs.digest }}
      - uses: makeplane/actions/sbom-attest@v1.7.0
        with:
          image: makeplane/example
          digest: ${{ steps.build.outputs.digest }}
```

### Inputs

| Input | Required | Default | Description |
|---|---|---|---|
| `image` | yes | | Image repository without tag or digest |
| `tag` | one of `tag`/`digest` | `""` | Tag to scan |
| `digest` | one of `tag`/`digest` | `""` | Index or manifest digest; wins over `tag` |
| `format` | no | `spdx-json` | `spdx-json` or `cyclonedx-json` |
| `upload-artifact` | no | `true` | Also upload the files as a workflow artifact |
| `syft-version` | no | `v1.38.0` | Syft version |
| `cosign-release` | no | `v3.0.6` | cosign version |

### Fetching an SBOM

```bash
cosign verify-attestation --type spdxjson \
  --certificate-identity-regexp '^https://github.com/<owner>/<repo>/' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  <image>@<platform digest> | jq -r '.payload | @base64d | fromjson | .predicate'
```

The attestation is on each platform's digest, not on the multi-arch index: list them with
`docker buildx imagetools inspect <image>:<tag>`.
