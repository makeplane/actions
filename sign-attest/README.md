# Sign and Attest Image GitHub Action

Signs a pushed image with keyless [cosign](https://docs.sigstore.dev/) and attaches a signed
[SLSA v1.0](https://slsa.dev/spec/v1.0/provenance) provenance attestation, then verifies both
before the step ends. It is the same signing that Plane's release images get, packaged so any
repository can use it after its own push.

### How it works

1. Resolves the image to a digest: either the `digest` you pass (for example
   `docker/build-push-action`'s `digest` output), or the digest of `tag`, cross-checked against the
   sha256 of the raw manifest bytes.
2. `cosign sign` on that digest. Signing is keyless: Sigstore's Fulcio issues a short-lived
   certificate for the workflow run, so there is no signing key to store or rotate.
3. Builds an SLSA v1.0 provenance predicate from the workflow context (repository, commit,
   workflow, run, and the inputs a person chose) and attaches it with
   `cosign attest --type slsaprovenance1`.
4. Verifies the signature and the attestation, retrying up to 5 times because a registry's
   referrers index can lag the writes for a few seconds.

The multi-line steps live in [`scripts/sign-attest/`](../scripts/sign-attest) (`resolve-digest.sh`,
`build-provenance.sh`, `verify.sh`), so they can be read, linted and run on their own.

Signatures and attestations are stored as OCI 1.1 referrers next to the image, so the tag list
does not change. They are permanent public entries in Sigstore's Rekor transparency log, so sign
only images you release, not branch or test builds.

### Requirements

- The job needs `permissions: id-token: write` (for the OIDC token) besides whatever it already has.
- The job must be logged in to the registry with push rights: the signature and attestation are pushed there.
- `docker buildx` and `jq` must be available (they are on GitHub-hosted and Blacksmith Ubuntu runners).

### Usage

After `docker/build-push-action`, using its digest:

```yaml
jobs:
  build:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: docker/login-action@v4
        with:
          username: ${{ secrets.DOCKERHUB_USERNAME }}
          password: ${{ secrets.DOCKERHUB_TOKEN }}
      - id: build
        uses: docker/build-push-action@v7
        with:
          push: true
          tags: makeplane/example:${{ github.ref_name }}
      - uses: makeplane/actions/sign-attest@v1.7.0
        with:
          image: makeplane/example
          digest: ${{ steps.build.outputs.digest }}
```

In a separate job after the push, by tag:

```yaml
      - uses: makeplane/actions/sign-attest@v1.7.0
        with:
          image: makeplane/example
          tag: v1.2.3
          internal-parameters: '{"dockerfile": "Dockerfile"}'
```

### Inputs

| Input | Required | Default | Description |
|---|---|---|---|
| `image` | yes | | Image repository without tag or digest, e.g. `makeplane/plane-mcp-server` |
| `tag` | one of `tag`/`digest` | `""` | Tag to resolve to a digest |
| `digest` | one of `tag`/`digest` | `""` | Manifest digest to sign; wins over `tag` |
| `external-parameters` | no | dispatch inputs, else `{}` | JSON object recorded as provenance `externalParameters.inputs` |
| `internal-parameters` | no | `{}` | JSON object recorded as provenance `internalParameters.build` |
| `builder-id` | no | the calling workflow | Provenance `runDetails.builder.id`; set it when the action runs inside a reusable workflow, which should be named instead |
| `cosign-release` | no | `v3.0.6` | cosign version to install |

### Outputs

| Output | Description |
|---|---|
| `digest` | The digest that was signed |
| `ref` | `<image>@<digest>` |

### Verifying

The certificate names the workflow that called this action, so each repository has its own
identity:

```bash
cosign verify \
  --certificate-identity-regexp '^https://github.com/<owner>/<repo>/' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  <image>@<digest>

cosign verify-attestation --type slsaprovenance1 \
  --certificate-identity-regexp '^https://github.com/<owner>/<repo>/' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  <image>@<digest>
```

Use cosign 3.x: older releases look for the legacy `.sig` tags and report no signatures.

The provenance is signed and produced by a hosted build service, which is SLSA Build Level 2.
It is not Level 3: the build definition can influence the workflow that produces the provenance.
