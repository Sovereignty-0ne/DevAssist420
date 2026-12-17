# DevAssist420 Runtime Integration

## Runtime topology

```text
iOS application
    |
    | /api/v1/chat, /api/v1/health
    v
127.0.0.1:9897  Node API
    |
    | DEVASSIST_INFERENCE_URL (required)
    v
Loopback-only inference service
    |
    v
Normalized response
```

The Node API binds to loopback only and defaults to port 9897. Non-loopback
`HOST` overrides are rejected. Browser CORS defaults to the local dashboard on
port 9898; additional origins must be explicitly configured. The Python
`SovereignAPIProvider` defaults to `http://127.0.0.1:9897/api/v1`.
Set `SOVEREIGN_API_URL` to override the API base URL. The Node API listens on
`127.0.0.1:9897` by default; `HOST` and `PORT` may be explicitly configured, but
`HOST` must remain loopback for direct operation. Explicit container binding is separately gated and does not provide remote authentication.

## Inference dispatch

Chat requests are dispatched only when `DEVASSIST_INFERENCE_URL` is set to
an HTTP loopback endpoint (127.0.0.1, localhost, or ::1). The adapter uses a
60-second upper-bounded timeout, disables redirects and streaming, sends
`messages`, `max_tokens`, and `context`, and normalizes OpenAI-compatible
`choices[0].message.content` or plain `text`, `response`, or `message`
fields.

If the provider is absent, remote, malformed, or unavailable, the API returns
503/502 and does not fabricate a chat answer. No remote provider fallback is
implemented.

## Client contract

- Node routes: `/api/v1/chat`, `/api/v1/health`.
- Swift clients use the same versioned routes.
- Python client sends `messages`, `max_tokens`, `stream: false`, and
  `context`; it accepts the Node response's `response` field.
- The Python client uses the standard library only and does not retry.

## Build authority

The Xcode project is the canonical iOS application build and currently sets an
iOS 15.0 deployment target. The nested `swift package/package.swift` is an
AppleProductTypes application manifest with a target path local to its own
folder; that folder has no application Swift sources. It is not a usable root
SwiftPM package in this repository state. Do not run root-level `swift build` as
a substitute for the Xcode build. The Xcode build is the supported build path;
the nested manifest remains an unresolved cleanup item.

The current Node.js CI and Python package workflows are configured for push and pull-request events on `main`. The DevAssist420 runtime verification workflow also has automatic branch/PR execution. Workflow status is commit-specific: inspect the exact run and logs before treating any result as current evidence. Other workflow files must be checked individually for their own triggers.

## Security status — NOT PRODUCTION AUTHENTICATED

The Python client can forward `SOVEREIGN_API_JWT`, but the current Node API
does not verify JWT signatures, issuer, audience, expiry, or claims. A bearer
header is not proof of authentication. The API is therefore restricted to
loopback by default. Production startup also requires `DEVASSIST_STATE_SECRET`;
no hardcoded persistent-state HMAC key is used. JWT-backed authorization remains
BLOCKED pending the
canonical issuer/verification-key configuration and a verified owner identity
contract. Do not expose this API on a non-loopback interface.

The inference adapter rejects non-loopback endpoints. Configure
`DEVASSIST_INFERENCE_URL` with the exact local inference endpoint before chat
requests can succeed. Without it, chat returns `INFERENCE_PROVIDER_NOT_CONFIGURED`.
The adapter does not implement
provider authentication; the local inference service must remain within the
device trust boundary. A successful inference request records
`network_accessed: true`, `external_network_accessed: false`, and
`network_scope: loopback`; an unconfigured provider records no attempted network access.

## Verification commands

```bash
npm ci --prefix backend
npm run test:runtime --prefix backend
npm test --prefix backend -- --runInBand
PYTHONPATH=backend/python python3 -m unittest discover -s backend/python/tests -v
xcodebuild -project DevAssist-iOS.xcodeproj -scheme DevAssist-iOS \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

A successful file write or static inspection is not a build/test result.


## Shortcut route execution truth

The Shortcut route dispatches the `speak_response` capability through the configured loopback inference provider. Identity is taken only from the trusted upstream `req.sovereigntyIdentity` context; caller-supplied `actor_type`, `scope_match`, `confirmation`, and `override` fields are ignored. No such verified Gate/Keycloak identity middleware is currently mounted, so the route denies all requests with `OWNER_IDENTITY_UNVERIFIED`. Other capabilities (including command execution, memory mutation, and policy changes) remain unavailable even when an owner authorization override is present; no command or mutation executor is wired. The route does not synthesize a response from runtime metadata. A verified GateOne receipt authorizes only the receipt's task and capability; it does not sign the model output. If `DEVASSIST_INFERENCE_URL` is absent or the provider fails, the route returns an unavailable error and does not report execution as completed. Successful provider responses are explicitly marked as loopback network access. The authorization receipt verdict is `ML-DSA-87 / verified`; the separate model-output verdict remains `unattested` with `signature_status: not_implemented`.


## Remaining production blockers found during source review

- **Owner identity:** no trusted Gate/Keycloak middleware currently mounts
  `req.sovereigntyIdentity`. Shortcut requests now require a GateOne-signed authorization receipt. The Node API invokes the local Python verifier, which checks the BLAKE3-512 digest and ML-DSA-87 signature against `GATEONE_MLDSA87_PUBLIC_KEY_B64`; the receipt must bind the submitted task ID, requested capability, `devassist420` audience, and configured `DEVASSIST_OWNER_ID`. Missing Python PQC dependencies, public key, owner ID, receipt, or a failed check denies execution. Caller-provided actor, scope, confirmation, and override fields are not identity proof.
- **JWT:** the Python client can forward a bearer token, but the Node API does
  not verify its signature, issuer, audience, expiry, or claims.
- **Audit durability:** `recordEvidence` appends JSONL to a local file. It does
  not currently provide a cryptographic hash chain, signature, fsync durability,
  external anchor, or immutable storage. A successful append is not an
  cryptographically signed SCAR receipt. The current implementation emits unsigned local JSONL evidence only.
- **State integrity/confidentiality:** the Node state store writes JSON state
  without encryption. Its loader catches parse/read failures and silently
  returns defaults, which can conceal corruption and appear as data loss.
  HMAC-SHA256 memory tags provide integrity checks only; they are not encryption
  or owner identity authentication.
- **PQC:** GateOne authorization receipts are verified with ML-DSA-87 when the
  local Python PQC dependencies and pinned public key are configured. The
  model output itself remains unsigned and is explicitly marked
  `algorithm: none` / `signature_status: not_implemented`.

These are explicit blockers, not passing controls. Do not expose the API beyond
loopback or treat this branch as production authenticated.


## GateOne receipt configuration

The Shortcut route's authorization path requires these local runtime settings:

- `DEVASSIST_OWNER_ID`: exact owner identity expected in the signed receipt.
- `GATEONE_MLDSA87_PUBLIC_KEY_B64`: trusted GateOne ML-DSA-87 public key.
- `DEVASSIST_PYTHON`: optional Python executable override (default `python3`).
- Install the optional pinned verifier dependencies with `python3 -m pip install -r security/requirements-gate-receipt.txt`.

The request must include `taskId`, `capability`, and the GateOne `gate_authorization` receipt. The verifier runs locally with `spawn` (no shell), uses an SQLite one-use ledger keyed by authorization ID and audience, and fails closed on timeout, missing dependencies, invalid digest, invalid signature, expired receipt, replay, wrong audience, task mismatch, or scope mismatch.

GateOne's Python runtime can issue a signed receipt after its Genesis v3 authorization decision when an owner-controlled ML-DSA-87 signer callback is supplied. No HTTP receipt transport is claimed here; automatic receipt acquisition remains an integration item. The local inference response remains unattested even when its authorization receipt verifies.


## Protected API scope map

The Node API now applies the same signed GateOne verifier to these stateful or sensitive routes:

| Route family | Required receipt scope |
|---|---|
| Chat / provider dispatch | `provider.call` |
| Memory read | `memory.read` |
| Memory create | `memory.write` |
| Memory delete | `memory.delete` |
| Model inventory | `runtime.read` |
| Model selection / runtime configuration | `runtime.configure` |
| Security report | `security.read` |
| Shortcut inference | `speak_response` |

POST requests provide `taskId` and `gate_authorization` in the JSON body. GET requests provide `X-Gate-Task-ID` and `X-Gate-Authorization`, where the latter is a base64url-encoded receipt JSON object. Every receipt is one-use per audience; the local SQLite replay store rejects reuse of an authorization ID.

Health checks remain public and disclose only the bounded health status. The API denies protected operations when owner identity, the pinned GateOne public key, Python PQC dependencies, the replay database, or the receipt is unavailable. These records are append-only application evidence, not yet the independently verifiable SCAR ledger.
