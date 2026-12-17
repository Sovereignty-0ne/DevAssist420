"use strict";

const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { createShortcutRoute } = require("./local-control-plane");

function response() {
  return {
    statusCode: 200,
    body: null,
    status(code) { this.statusCode = code; return this; },
    json(value) { this.body = value; return this; },
  };
}

test("Shortcut inference runs only after a task-bound GateOne receipt is verified", async () => {
  const evidencePath = path.join(os.tmpdir(), `devassist-gate-receipt-${process.pid}.jsonl`);
  process.env.DEVASSIST_EVIDENCE_PATH = evidencePath;
  const calls = [];
  const route = createShortcutRoute({
    ownerIdentity: "owner:device",
    verifyGateAuthorization: async (raw, taskId, capability) => {
      calls.push({ raw, taskId, capability });
      return {
        issuer: "gateone",
        allowed: true,
        task_id: "task-1",
        actor_id: "owner:device",
        audiences: ["devassist420"],
        scopes: ["speak_response"],
        authorization_id: "auth-1",
        capability_id: "cap-speak",
        policy_hash: "policy-v1",
        digest: "a".repeat(128),
      };
    },
    executeInference: async () => "loopback inference output",
    stateStore: {
      selectedModel: { id: "local-model" },
      state: { maxTokens: 128 },
      recordUsage: jest.fn(),
    },
    logger: { warn: jest.fn() },
  });
  const req = {
    body: {
      text: "speak this response",
      taskId: "task-1",
      capability: "speak_response",
      gate_authorization: { signature_b64: "signed-receipt" },
    },
  };
  const res = response();
  try {
    await route(req, res);
    expect(calls).toHaveLength(1);
    expect(calls[0].taskId).toBe("task-1");
    expect(calls[0].capability).toBe("speak_response");
    expect(res.statusCode).toBe(200);
    expect(res.body.status).toBe("completed");
    expect(res.body.authorization.decision).toBe("GATE_AUTHORIZED");
    expect(res.body.authorization.verdict).toEqual({
      algorithm: "ML-DSA-87",
      signature_status: "verified",
    });
    expect(res.body.verdict).toEqual({
      action: "unattested",
      algorithm: "none",
      signature_status: "not_implemented",
      final_output_hash: expect.any(String),
    });
  } finally {
    delete process.env.DEVASSIST_EVIDENCE_PATH;
    if (fs.existsSync(evidencePath)) fs.unlinkSync(evidencePath);
  }
});

test("Shortcut route denies a verified receipt for another actor", async () => {
  const executeInference = jest.fn();
  const route = createShortcutRoute({
    ownerIdentity: "owner:device",
    verifyGateAuthorization: async () => ({
      issuer: "gateone",
      allowed: true,
      task_id: "task-1",
      actor_id: "owner:other",
      audiences: ["devassist420"],
      scopes: ["speak_response"],
      authorization_id: "auth-1",
      capability_id: "cap-speak",
      policy_hash: "policy-v1",
      digest: "b".repeat(128),
    }),
    executeInference,
    stateStore: { selectedModel: { id: "local" }, state: { maxTokens: 64 }, recordUsage: jest.fn() },
    logger: { warn: jest.fn() },
  });
  const req = { body: { text: "speak", taskId: "task-1", capability: "speak_response", gate_authorization: {} } };
  const res = response();
  await route(req, res);
  expect(res.statusCode).toBe(403);
  expect(res.body.code).toBe("GATE_AUTHORIZATION_INVALID");
  expect(executeInference).not.toHaveBeenCalled();
});
