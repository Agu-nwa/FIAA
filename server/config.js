import { z } from "zod";

const booleanFromString = z.string().transform(value => value === "true");

const configSchema = z.object({
  NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
  HOST: z.string().default("127.0.0.1"),
  PORT: z.coerce.number().int().min(1).max(65535).default(3000),
  DATABASE_URL: z.string().min(1),
  ADMIN_DATABASE_URL: z.string().min(1).optional(),
  ADMIN_OIDC_ISSUER: z.string().url().optional(),
  ADMIN_OIDC_AUDIENCE: z.string().min(1).optional(),
  ADMIN_OIDC_JWKS_URL: z.string().url().optional(),
  DATABASE_SSL: booleanFromString.default("false"),
  COOKIE_SECRET: z.string().min(32),
  PUBLIC_WEB_ORIGIN: z.string().url(),
  PUBLIC_ASSET_BASE_URL: z.string().url(),
  SERVE_STOREFRONT: booleanFromString.default("true"),
  PUBLIC_INDEXING: booleanFromString.default("false"),
  TRUST_PROXY: booleanFromString.default("false"),
  PAYMENT_PROVIDER: z.string().regex(/^[a-z0-9][a-z0-9-]{1,49}$/).optional(),
  OBJECT_STORAGE_PROVIDER: z.string().regex(/^[a-z0-9][a-z0-9-]{1,49}$/).optional(),
  NOTIFICATION_CHANNELS: z.string().optional()
}).superRefine((value, context) => {
  const identity = [value.ADMIN_OIDC_ISSUER, value.ADMIN_OIDC_AUDIENCE, value.ADMIN_OIDC_JWKS_URL];
  if (identity.some(Boolean) && !identity.every(Boolean)) {
    context.addIssue({ code: "custom", path: ["ADMIN_OIDC_ISSUER"], message: "All ADMIN_OIDC settings must be configured together" });
  }
  if (value.ADMIN_DATABASE_URL && !identity.every(Boolean)) {
    context.addIssue({ code: "custom", path: ["ADMIN_DATABASE_URL"], message: "Administration database access requires complete OIDC verification settings" });
  }
  if (value.NODE_ENV === "production" && !value.PAYMENT_PROVIDER) {
    context.addIssue({ code: "custom", path: ["PAYMENT_PROVIDER"], message: "A live payment provider is required in production" });
  }
  if (value.NODE_ENV === "production" && !value.OBJECT_STORAGE_PROVIDER) {
    context.addIssue({ code: "custom", path: ["OBJECT_STORAGE_PROVIDER"], message: "Verified product image storage is required in production" });
  }
  const channels = (value.NOTIFICATION_CHANNELS || "").split(",").map(item => item.trim()).filter(Boolean);
  if (value.NODE_ENV === "production" && (!channels.includes("whatsapp") || !channels.includes("email"))) {
    context.addIssue({ code: "custom", path: ["NOTIFICATION_CHANNELS"], message: "Production requires approved whatsapp and email notification adapters" });
  }
  if (channels.some(channel => !["email", "whatsapp", "sms", "internal"].includes(channel))) {
    context.addIssue({ code: "custom", path: ["NOTIFICATION_CHANNELS"], message: "Contains an unsupported notification channel" });
  }
  if (value.NODE_ENV === "production" && (!value.ADMIN_DATABASE_URL || !identity.every(Boolean))) {
    context.addIssue({ code: "custom", path: ["ADMIN_DATABASE_URL"], message: "Dedicated admin database credentials and complete OIDC settings are required in production" });
  }
});

export function loadConfig(environment = process.env) {
  const parsed = configSchema.safeParse(environment);
  if (!parsed.success) {
    const details = parsed.error.issues.map(issue => `${issue.path.join(".")}: ${issue.message}`).join("; ");
    throw new Error(`Invalid server configuration: ${details}`);
  }
  return {
    nodeEnv: parsed.data.NODE_ENV,
    host: parsed.data.HOST,
    port: parsed.data.PORT,
    databaseUrl: parsed.data.DATABASE_URL,
    adminDatabaseUrl: parsed.data.ADMIN_DATABASE_URL,
    adminOidc: parsed.data.ADMIN_OIDC_ISSUER ? {
      issuer: parsed.data.ADMIN_OIDC_ISSUER,
      audience: parsed.data.ADMIN_OIDC_AUDIENCE,
      jwksUrl: parsed.data.ADMIN_OIDC_JWKS_URL
    } : null,
    databaseSsl: parsed.data.DATABASE_SSL,
    cookieSecret: parsed.data.COOKIE_SECRET,
    publicWebOrigin: parsed.data.PUBLIC_WEB_ORIGIN,
    publicAssetBaseUrl: parsed.data.PUBLIC_ASSET_BASE_URL.replace(/\/$/, ""),
    serveStorefront: parsed.data.SERVE_STOREFRONT,
    publicIndexing: parsed.data.PUBLIC_INDEXING,
    trustProxy: parsed.data.TRUST_PROXY,
    paymentProvider: parsed.data.PAYMENT_PROVIDER || null,
    objectStorageProvider: parsed.data.OBJECT_STORAGE_PROVIDER || null,
    notificationChannels: (parsed.data.NOTIFICATION_CHANNELS || "").split(",").map(item => item.trim()).filter(Boolean)
  };
}
