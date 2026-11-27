const sensitiveLogPaths = [
  "req.headers.authorization",
  "req.headers.cookie",
  "req.headers.x-signature",
  "req.headers.x-paystack-signature",
  "req.headers.verif-hash",
  "res.headers.set-cookie",
  "headers.authorization",
  "headers.cookie",
  "headers.x-signature",
  "headers.x-paystack-signature",
  "headers.verif-hash",
  "err.config.headers.authorization",
  "err.config.headers.cookie"
];

export function productionLoggerOptions(nodeEnv) {
  return {
    level: nodeEnv === "production" ? "info" : "debug",
    redact: { paths: sensitiveLogPaths, censor: "[REDACTED]" }
  };
}

export { sensitiveLogPaths };
