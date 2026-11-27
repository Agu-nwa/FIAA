import { buildApp } from "../server/app.js";

const row = {
  id: "0068f486-d9cb-4201-8fe2-6194025b787e", sku: "D5468", slug: "fiaa-d5468-front-brake-pad",
  name: "FIAA D5468 Front Brake Pad", product_kind: "brake_pad", category_name: "Brake Pads",
  short_description: "Front brake pad set", description: "Owner-reviewed product description.", axle_position: "front",
  currency: "NGN", amount_minor: 125000, available_quantity: 8, width_mm: "120.5", height_mm: "55", thickness_mm: "16",
  warranty_text: "Published warranty terms apply.",
  images: [
    { storageKey: "assets/hero/fiaa-products.webp", alt: "FIAA brake products and packaging", role: "primary", width: 1440, height: 900 },
    { storageKey: "brand/fiaa-evolution-pack-logo.png", alt: "FIAA Evolution product packaging logo", role: "packaging", width: 900, height: 600 }
  ],
  oem_references: [{ reference: "04465-0E010" }],
  fitments: [{ make: "Toyota", model: "Camry", yearFrom: 2012, yearTo: 2017, engine: "2.5L", position: "front" }]
};
const db = { async query(text) {
  if (text.includes("storefront_product_details")) return { rows: [row] };
  if (text.includes("application_readiness")) return { rows: [{ readiness: { ready: true, schemaVersion: 20, expectedSchemaVersion: 20 } }] };
  return { rows: [] };
} };
if (!process.env.NODE_TEST_CONTEXT) {
  const app = await buildApp({ db, config: { nodeEnv: "test", trustProxy: false, cookieSecret: "preview-secret-with-at-least-32-characters", publicWebOrigin: "http://127.0.0.1:4182", publicAssetBaseUrl: "http://127.0.0.1:4182", serveStorefront: true, publicIndexing: false } });
  await app.listen({ host: "127.0.0.1", port: 4182 });
  process.on("SIGTERM", () => app.close());
}
