#!/usr/bin/env python3
"""Fail-closed verifier for GateOne BLAKE3-512 / ML-DSA-87 receipts."""
from __future__ import annotations

import base64
import json
import os
import sqlite3
import stat
import sys
from pathlib import Path
from datetime import datetime, timezone

from blake3 import blake3

REQUIRED = {
    "schema_version", "hash_algorithm", "signature_algorithm", "issuer",
    "audiences", "task_id", "authorization_id", "allowed", "actor_id",
    "capability_id", "scopes", "policy_hash", "evidence_sequence",
    "issued_at", "expires_at", "digest", "signature_b64",
}


def verify(receipt, task_id, capability, expected_actor_id, public_key_b64):
    if not isinstance(receipt, dict) or set(receipt) != REQUIRED:
        return False, "RECEIPT_SCHEMA_INVALID"
    if receipt["schema_version"] != "sovereignty.gate.authorization.v1":
        return False, "RECEIPT_SCHEMA_UNSUPPORTED"
    if receipt["hash_algorithm"] != "BLAKE3-512" or receipt["signature_algorithm"] != "ML-DSA-87":
        return False, "RECEIPT_ALGORITHM_UNSUPPORTED"
    if receipt["issuer"] != "gateone" or receipt["allowed"] is not True:
        return False, "RECEIPT_NOT_AUTHORIZED"
    if "devassist420" not in receipt["audiences"]:
        return False, "RECEIPT_AUDIENCE_MISMATCH"
    if receipt["task_id"] != task_id:
        return False, "RECEIPT_TASK_MISMATCH"
    if not isinstance(expected_actor_id, str) or receipt["actor_id"] != expected_actor_id:
        return False, "RECEIPT_ACTOR_MISMATCH"
    if not isinstance(receipt["scopes"], list) or capability not in receipt["scopes"]:
        return False, "RECEIPT_SCOPE_MISMATCH"
    if not all(isinstance(receipt.get(k), str) and receipt[k].strip() for k in (
        "authorization_id", "actor_id", "capability_id", "policy_hash",
        "issued_at", "expires_at", "digest", "signature_b64"
    )):
        return False, "RECEIPT_BINDING_MISSING"
    if len(receipt["digest"]) != 128:
        return False, "RECEIPT_DIGEST_LENGTH_INVALID"
    unsigned = {key: receipt[key] for key in REQUIRED if key not in {"digest", "signature_b64"}}
    canonical = json.dumps(unsigned, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    digest = blake3(canonical).hexdigest(length=64)
    if digest != receipt["digest"]:
        return False, "RECEIPT_DIGEST_MISMATCH"
    try:
        issued = datetime.fromisoformat(receipt["issued_at"].replace("Z", "+00:00"))
        expires = datetime.fromisoformat(receipt["expires_at"].replace("Z", "+00:00"))
        if issued.tzinfo is None or expires.tzinfo is None:
            return False, "RECEIPT_TIMEZONE_MISSING"
        now = datetime.now(timezone.utc)
        if issued.timestamp() > now.timestamp() + 30 or expires <= now or expires <= issued:
            return False, "RECEIPT_EXPIRED_OR_NOT_YET_VALID"
        signature = base64.b64decode(receipt["signature_b64"], validate=True)
        public_key = base64.b64decode(public_key_b64, validate=True)
        import oqs
        with oqs.Signature("ML-DSA-87") as verifier:
            if verifier.verify(bytes.fromhex(digest), signature, public_key) is not True:
                return False, "RECEIPT_SIGNATURE_INVALID"
    except ImportError:
        return False, "PQC_BACKEND_UNAVAILABLE"
    except (ValueError, TypeError, OverflowError):
        return False, "RECEIPT_CRYPTO_OR_TIME_INVALID"
    return True, "GATE_RECEIPT_VERIFIED"



def consume_once(authorization_id, audience, digest):
    configured = os.environ.get("DEVASSIST_GATE_RECEIPT_DB", "")
    database = Path(configured).expanduser() if configured else Path.home() / ".devassist" / "gate-receipts.sqlite3"
    if not database.is_absolute() or database == Path("/") or database.name in {"", ".", ".."}:
        return False
    if not database.parent.exists():
        database.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        try:
            os.chmod(database.parent, 0o700)
        except OSError:
            return False
    try:
        parent_mode = stat.S_IMODE(database.parent.stat().st_mode)
    except OSError:
        return False
    if parent_mode & 0o077:
        return False
    if database.exists() and database.is_symlink():
        return False
    previous_umask = os.umask(0o077)
    try:
        connection = sqlite3.connect(database, timeout=5.0, isolation_level=None)
    except sqlite3.Error:
        return False
    finally:
        os.umask(previous_umask)
    try:
        connection.execute("PRAGMA journal_mode=WAL")
        connection.execute("PRAGMA synchronous=FULL")
        connection.execute("CREATE TABLE IF NOT EXISTS receipt_uses (authorization_id TEXT NOT NULL, audience TEXT NOT NULL, digest TEXT NOT NULL, consumed_at TEXT NOT NULL, PRIMARY KEY(authorization_id, audience))")
        connection.execute("BEGIN IMMEDIATE")
        try:
            connection.execute(
                "INSERT INTO receipt_uses(authorization_id,audience,digest,consumed_at) VALUES(?,?,?,?)",
                (authorization_id, audience, digest, datetime.now(timezone.utc).isoformat()),
            )
        except sqlite3.IntegrityError:
            connection.execute("ROLLBACK")
            return False
        connection.execute("COMMIT")
        try:
            os.chmod(database, 0o600)
        except OSError:
            pass
        return True
    except sqlite3.Error:
        try:
            connection.execute("ROLLBACK")
        except sqlite3.Error:
            pass
        return False
    finally:
        connection.close()


def main():
    try:
        request = json.load(sys.stdin)
        public_key = os.environ.get("GATEONE_MLDSA87_PUBLIC_KEY_B64", "")
        if not public_key:
            raise ValueError("GATEONE_MLDSA87_PUBLIC_KEY_B64 is not configured")
        ok, reason = verify(
            request.get("receipt"),
            request.get("task_id"),
            request.get("capability"),
            request.get("expected_actor_id"),
            public_key,
        )
        if ok and not consume_once(
            request["receipt"]["authorization_id"],
            "devassist420",
            request["receipt"]["digest"],
        ):
            ok, reason = False, "RECEIPT_REPLAYED_OR_REPLAY_STORE_UNAVAILABLE"
        result = {"verified": ok, "reason": reason}
        if ok:
            result["receipt"] = request["receipt"]
        sys.stdout.write(json.dumps(result, separators=(",", ":")))
        return 0 if ok else 1
    except Exception as exc:
        sys.stdout.write(json.dumps({"verified": False, "reason": "VERIFIER_UNAVAILABLE", "detail": str(exc)}, separators=(",", ":")))
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
