"use strict";

const { createGateReceiptVerifier } = require("./gate-receipt-verifier");

test("GateOne verifier fails closed without a pinned public key", async () => {
  const verify = createGateReceiptVerifier({ publicKeyB64: "" });
  await expect(verify({ signature_b64: "forged" }, "task-1", "speak_response")).resolves.toBeNull();
});

test("GateOne verifier rejects malformed task and capability bindings before spawning Python", async () => {
  const verify = createGateReceiptVerifier({ publicKeyB64: "configured-public-key" });
  await expect(verify({}, "", "speak_response")).resolves.toBeNull();
  await expect(verify({}, "task-1", "")).resolves.toBeNull();
});
