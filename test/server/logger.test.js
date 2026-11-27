import assert from "node:assert/strict";
import { test } from "node:test";
import { productionLoggerOptions, sensitiveLogPaths } from "../../server/logger.js";

test("production logging is structured at info level and redacts authentication material", () => {
  const options = productionLoggerOptions("production");
  assert.equal(options.level, "info");
  assert.equal(options.redact.censor, "[REDACTED]");
  for (const path of [
    "req.headers.authorization",
    "req.headers.cookie",
    "req.headers.x-signature",
    "req.headers.x-paystack-signature",
    "req.headers.verif-hash",
    "res.headers.set-cookie"
  ]) assert.ok(sensitiveLogPaths.includes(path), `${path} must be redacted`);
});

test("non-production logging keeps the same secret redaction policy", () => {
  const options = productionLoggerOptions("development");
  assert.equal(options.level, "debug");
  assert.deepEqual(options.redact.paths, sensitiveLogPaths);
});
