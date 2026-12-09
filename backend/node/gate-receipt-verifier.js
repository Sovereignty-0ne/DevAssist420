"use strict";

const { spawn } = require("node:child_process");
const path = require("node:path");

function createGateReceiptVerifier({
  pythonPath = process.env.DEVASSIST_PYTHON || "python3",
  publicKeyB64 = process.env.GATEONE_MLDSA87_PUBLIC_KEY_B64 || "",
  timeoutMs = 5000,
  scriptPath = path.resolve(__dirname, "../../security/verify_gate_receipt.py"),
} = {}) {
  return function verifyGateReceipt(receipt, taskId, capability, expectedActorId = "") {
    return new Promise((resolve) => {
      if (!publicKeyB64 || typeof taskId !== "string" || !taskId.trim() ||
          typeof capability !== "string" || !capability.trim() ||
          typeof expectedActorId !== "string" || !expectedActorId.trim()) {
        return resolve(null);
      }
      let input;
      try {
        input = JSON.stringify({ receipt, task_id: taskId, capability, expected_actor_id: expectedActorId });
      } catch {
        return resolve(null);
      }
      if (Buffer.byteLength(input) > 32768) return resolve(null);

      let stdout = "";
      let settled = false;
      const finish = (value) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        resolve(value);
      };
      const child = spawn(pythonPath, [scriptPath], {
        shell: false,
        windowsHide: true,
        env: { ...process.env, GATEONE_MLDSA87_PUBLIC_KEY_B64: publicKeyB64 },
        stdio: ["pipe", "pipe", "ignore"],
      });
      const timer = setTimeout(() => {
        child.kill("SIGKILL");
        finish(null);
      }, timeoutMs);

      child.on("error", () => finish(null));
      child.stdout.setEncoding("utf8");
      child.stdout.on("data", (chunk) => {
        stdout += chunk;
        if (Buffer.byteLength(stdout) > 65536) {
          child.kill("SIGKILL");
          finish(null);
        }
      });
      child.on("close", (code) => {
        if (code !== 0 || settled) return finish(null);
        try {
          const result = JSON.parse(stdout);
          if (result?.verified !== true || result.receipt?.task_id !== taskId) {
            return finish(null);
          }
          finish(result.receipt);
        } catch {
          finish(null);
        }
      });
      child.stdin.on("error", () => finish(null));
      child.stdin.end(input);
    });
  };
}

module.exports = { createGateReceiptVerifier };
