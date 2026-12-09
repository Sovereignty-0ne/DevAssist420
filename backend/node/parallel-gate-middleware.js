"use strict";

/**
 * Fail-closed middleware for Parallel routes.
 * A plain object or isValidFor() method is not a trust proof. The verifier
 * must validate the signed GateOne receipt with the pinned ML-DSA-87 key.
 */
function createParallelGateAuthorizationMiddleware({ verifyGateAuthorization }) {
  return async function requireParallelGateAuthorization(req, res, next) {
    const taskId = req.body && req.body.taskId;
    const capability = req.body && req.body.capability;
    const expectedActorId = req.app && req.app.locals && req.app.locals.ownerIdentity;
    const receipt = req.body && req.body.gate_authorization;
    if (typeof verifyGateAuthorization !== "function" ||
        typeof taskId !== "string" || !taskId.trim() ||
        typeof capability !== "string" || !capability.trim() ||
        typeof expectedActorId !== "string" || !expectedActorId.trim() ||
        !receipt || typeof receipt !== "object" || Array.isArray(receipt)) {
      return res.status(403).json({
        error: "Parallel execution denied",
        code: "GATE_AUTHORIZATION_REQUIRED"
      });
    }

    let verified = null;
    try {
      verified = await verifyGateAuthorization(receipt, taskId, capability, expectedActorId);
    } catch {
      verified = null;
    }
    if (!verified || verified.task_id !== taskId ||
        verified.allowed !== true || !Array.isArray(verified.scopes) ||
        !verified.scopes.includes(capability)) {
      return res.status(403).json({
        error: "Parallel execution denied",
        code: "GATE_AUTHORIZATION_INVALID"
      });
    }

    req.sovereigntyAuthorization = verified;
    req.parallelTaskId = taskId;
    return next();
  };
}

function requireParallelGateAuthorization(req, res, next) {
  const verifier = req.app && req.app.locals && req.app.locals.verifyGateAuthorization;
  return createParallelGateAuthorizationMiddleware({
    verifyGateAuthorization: verifier
  })(req, res, next);
}

module.exports = {
  createParallelGateAuthorizationMiddleware,
  requireParallelGateAuthorization,
};
