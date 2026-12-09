# Sovereignty Company Pipes — Integration Contract

This repository participates in `SOVEREIGNTY_COMPANY_PIPES/1.0`. This is a shared contract and wiring map, not proof runtime adapters are active. Each lane remains fail-closed until its real adapter, task-bound authorization, egress policy, tests, and SCAR receipt pass.

- Ten isolated company pipes; five identities named, five unassigned and unable to execute.
- DevAssist420 is a separate translator/coordinator, never authority.
- GateOne and Sovereignty-AI-Gate own authorization/policy decisions.
- Honeypot is isolated from production credentials and trusted data.
- Watchdog is independent and read-only.
- SCAR records attributed, append-only evidence.
- LOCAL/HYBRID/ONLINE require explicit policy and per-lane egress allowlists.

No pipe is marked live by this file. Unknown identity, missing contracts, failed syntax/tests, stale source SHA, or missing authorization means DENY.


## Genesis v3 / GateOne receipt integration checkpoint

The integration branch now contains a concrete receipt-verification path:

1. Genesis v3 defines the canonical BLAKE3-512 envelope and ML-DSA-87 signature profile.
2. GateOne's local runtime verifies the Genesis envelope and can issue a short-lived GateAuthorization receipt only after an ALLOW decision and only when an owner-controlled signer callback is supplied.
3. Sovereignty-AI-Gate has a cryptographic GateOne receipt verifier that binds issuer, audience, task ID, actor, scope, expiry, policy hash, digest, and ML-DSA-87 signature.
4. DevAssist420's Shortcut route invokes a local Python verifier (no shell) before inference dispatch. It binds the receipt actor to `DEVASSIST_OWNER_ID` and requires the `devassist420` audience and requested capability scope.

### Configuration and remaining boundary

DevAssist receipt verification requires `GATEONE_MLDSA87_PUBLIC_KEY_B64`, `DEVASSIST_OWNER_ID`, and the optional pinned Python dependencies in `security/requirements-gate-receipt.txt`. Missing configuration or any verification failure denies the request.

There is not yet an automatic GateOne-to-DevAssist receipt transport. A receipt must be issued by the local GateOne runtime using the owner-controlled signer callback and supplied to DevAssist. The model output itself remains unattested; only the GateOne authorization receipt is verified. The DevAssist evidence file is append-only at the application level but is not yet a hardware-backed immutable SCAR ledger.

The company pipes remain **NOT_LIVE** until provider adapters, GateOne receipt transport, key custody, durable SCAR integration, and independent end-to-end verification all pass. No provider credentials or repository writes are delegated by this branch.
