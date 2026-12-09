"use strict";

const {
  createParallelGateAuthorizationMiddleware,
  requireParallelGateAuthorization,
} = require("./parallel-gate-middleware");

function response() {
  return {
    statusCode: 200,
    body: null,
    status(code) { this.statusCode = code; return this; },
    json(value) { this.body = value; return this; }
  };
}

test("missing verifier or receipt is denied", async () => {
  const req = { body: { taskId: "task-1", capability: "parallel.execute" } };
  const res = response();
  let continued = false;
  await requireParallelGateAuthorization(req, res, () => { continued = true; });
  expect(res.statusCode).toBe(403);
  expect(res.body.code).toBe("GATE_AUTHORIZATION_REQUIRED");
  expect(continued).toBe(false);
});

test("a caller-provided isValidFor method is not accepted as a signature proof", async () => {
  const req = {
    body: {
      taskId: "task-1",
      capability: "parallel.execute",
      gate_authorization: { isValidFor: () => true },
    },
    app: { locals: { ownerIdentity: "owner:device", verifyGateAuthorization: async () => null } },
  };
  const res = response();
  await requireParallelGateAuthorization(req, res, () => {});
  expect(res.statusCode).toBe(403);
  expect(res.body.code).toBe("GATE_AUTHORIZATION_INVALID");
});

test("verified signed task-bound receipt proceeds", async () => {
  const receipt = {
    task_id: "task-1",
    allowed: true,
    scopes: ["parallel.execute"],
    authorization_id: "auth-1",
  };
  const middleware = createParallelGateAuthorizationMiddleware({
    verifyGateAuthorization: async (raw, taskId, capability, expectedActorId) => {
      expect(raw.signature_b64).toBe("signed");
      expect(taskId).toBe("task-1");
      expect(capability).toBe("parallel.execute");
      expect(expectedActorId).toBe("owner:device");
      return receipt;
    },
  });
  const req = {
    body: {
      taskId: "task-1",
      capability: "parallel.execute",
      gate_authorization: { signature_b64: "signed" },
    },
    app: { locals: { ownerIdentity: "owner:device" } },
  };
  const res = response();
  let continued = false;
  await middleware(req, res, () => { continued = true; });
  expect(continued).toBe(true);
  expect(req.parallelTaskId).toBe("task-1");
  expect(req.sovereigntyAuthorization).toBe(receipt);
});
