from __future__ import annotations

import base64
import json
import os
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest
from blake3 import blake3

SCRIPT = Path(__file__).resolve().parent / "verify_gate_receipt.py"


def _receipt(sign, now):
    unsigned = {
        "schema_version": "sovereignty.gate.authorization.v1",
        "hash_algorithm": "BLAKE3-512",
        "signature_algorithm": "ML-DSA-87",
        "issuer": "gateone",
        "audiences": ["sovereignty-ai-gate", "devassist420"],
        "task_id": "task-1",
        "authorization_id": "auth-1",
        "allowed": True,
        "actor_id": "owner:device",
        "capability_id": "cap-speak",
        "scopes": ["speak_response"],
        "policy_hash": "policy-v1",
        "evidence_sequence": 12,
        "issued_at": now.isoformat(),
        "expires_at": (now + timedelta(minutes=2)).isoformat(),
    }
    canonical = json.dumps(unsigned, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()
    digest = blake3(canonical).hexdigest(length=64)
    return {
        **unsigned,
        "digest": digest,
        "signature_b64": base64.b64encode(sign(bytes.fromhex(digest))).decode("ascii"),
    }


def _run(receipt, public_key_b64, database_path):
    env = dict(os.environ, GATEONE_MLDSA87_PUBLIC_KEY_B64=public_key_b64, DEVASSIST_GATE_RECEIPT_DB=str(database_path))
    return subprocess.run(
        [sys.executable, str(SCRIPT)],
        input=json.dumps({
            "receipt": receipt,
            "task_id": "task-1",
            "capability": "speak_response",
            "expected_actor_id": "owner:device",
        }),
        text=True,
        capture_output=True,
        env=env,
        check=False,
    )


def test_gateone_receipt_verifier_accepts_once_and_rejects_replay_or_tampering(tmp_path):
    oqs = pytest.importorskip("oqs", reason="ML-DSA-87 backend unavailable")
    now = datetime.now(timezone.utc)
    with oqs.Signature("ML-DSA-87") as signer:
        public_key = signer.generate_keypair()
        public_key_b64 = base64.b64encode(public_key).decode("ascii")
        receipt = _receipt(signer.sign, now)
        database_path = tmp_path / "receipt-replay.sqlite3"
        valid = _run(receipt, public_key_b64, database_path)
        assert valid.returncode == 0
        assert json.loads(valid.stdout)["verified"] is True
        replay = _run(receipt, public_key_b64, database_path)
        assert replay.returncode != 0
        assert json.loads(replay.stdout)["reason"] == "RECEIPT_REPLAYED_OR_REPLAY_STORE_UNAVAILABLE"

        tampered = dict(receipt)
        tampered["scopes"] = ["execute_local_command"]
        denied = _run(tampered, public_key_b64, tmp_path / "tampered.sqlite3")
        assert denied.returncode != 0
        assert json.loads(denied.stdout)["verified"] is False


def test_gateone_receipt_verifier_fails_closed_on_missing_public_key(monkeypatch):
    monkeypatch.delenv("GATEONE_MLDSA87_PUBLIC_KEY_B64", raising=False)
    result = subprocess.run(
        [sys.executable, str(SCRIPT)],
        input=json.dumps({"receipt": {}, "task_id": "task-1", "capability": "speak_response"}),
        text=True,
        capture_output=True,
        check=False,
    )
    assert result.returncode != 0
    assert json.loads(result.stdout)["verified"] is False
