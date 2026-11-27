import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";

const root = new URL("../../", import.meta.url);

test("storefront checkout exposes fee and total before order submission", async () => {
  const [html, script] = await Promise.all([readFile(new URL("index.html", root), "utf8"), readFile(new URL("app.js", root), "utf8")]);
  assert.match(html, /id="checkoutSubtotal"/);
  assert.match(html, /id="checkoutDelivery"/);
  assert.match(html, /id="checkoutTotal"/);
  assert.match(script, /method\.fee\.currency === state\.cart\?\.currency/);
  assert.match(script, /state\.cart\.subtotal\.amountMinor \+ method\.fee\.amountMinor/);
  assert.doesNotMatch(script, /maximumFractionDigits:\s*0/);
});

test("storefront persists checkout idempotency and protects restricted browser storage", async () => {
  const script = await readFile(new URL("app.js", root), "utf8");
  assert.match(script, /fiaaCheckoutKey:\$\{state\.cart\.id\}/);
  assert.match(script, /readStorage\(sessionStorage, checkoutStorageKey\)/);
  assert.match(script, /writeStorage\(sessionStorage, checkoutStorageKey, state\.checkoutKey\)/);
  assert.match(script, /removeStorage\(sessionStorage, checkoutStorageKey\)/);
  assert.match(script, /function readStorage\(storage, key\) \{ try/);
});

test("mobile cart provides bounded accessible quantity controls", async () => {
  const script = await readFile(new URL("app.js", root), "utf8");
  assert.match(script, /data-cart-quantity/);
  assert.match(script, /aria-label="Decrease/);
  assert.match(script, /aria-label="Increase/);
  assert.match(script, /item\.quantity >= item\.availableQuantity \? " disabled"/);
  assert.match(script, /setCartItem\(quantityButton\.dataset\.cartSku, Number\(quantityButton\.dataset\.cartQuantity\)\)/);
});

test("private order page renders safe payment, delivery and shipment status with refresh", async () => {
  const script = await readFile(new URL("order-page.js", root), "utf8");
  assert.match(script, /order\.payment/);
  assert.match(script, /order\.deliveryMethod/);
  assert.match(script, /order\.shipment/);
  assert.match(script, /trackingNumber/);
  assert.match(script, /aria-current="step"/);
  assert.match(script, /Refresh status/);
  assert.match(script, /30_000/);
  assert.doesNotMatch(script, /customer\.email|customer\.phone|deliveryAddress|internalNote|providerPayload/);
});

test("car guide exposes only owner-published content and hides empty navigation", async () => {
  const html = await readFile(new URL("index.html", root), "utf8");
  const script = await readFile(new URL("app.js", root), "utf8");
  assert.match(html, /id="guides"[^>]*hidden/);
  assert.equal((html.match(/data-guide-link hidden/g) || []).length, 4);
  assert.match(script, /response\.items\.filter\(page => page\.pageType === "guide"\)/);
  assert.match(script, /href="\/pages\/\$\{encodeURIComponent\(page\.slug\)\}"/);
  assert.match(script, /guideSection\.hidden = guides\.length === 0/);
  assert.doesNotMatch(script, /5 signs your brake pads|What every driver should keep/);
});

test("unverified contact details and marketing claims are not hardcoded into the storefront", async () => {
  const html = await readFile(new URL("index.html", root), "utf8");
  const script = await readFile(new URL("app.js", root), "utf8");
  assert.doesNotMatch(html, /0816 332 1810|2348163321810|AW4\/12B|Nkwo Nnewi|8:00am|Trusted by everyday|Quality you can trust/);
  assert.match(html, /id="support" hidden/);
  assert.equal((html.match(/data-contact-link hidden/g) || []).length, 4);
  assert.match(script, /page\.slug === "contact" && page\.pageType === "support"/);
  assert.match(script, /supportSection\.hidden = !contact/);
});

test("mobile storefront reserves image space and prioritizes only the LCP artwork", async () => {
  const html = await readFile(new URL("index.html", root), "utf8");
  const styles = await readFile(new URL("styles.css", root), "utf8");
  assert.match(html, /rel="preload" as="image" href="assets\/hero\/fiaa-products\.webp" fetchpriority="high"/);
  assert.match(html, /fiaa-products\.webp[^>]+width="1920" height="1920"[^>]+fetchpriority="high"/);
  assert.equal((html.match(/width="1920" height="1920"/g) || []).length, 3);
  assert.equal((html.match(/loading="lazy" decoding="async" fetchpriority="low"/g) || []).length, 2);
  assert.equal((html.match(/fiaa-logo-pack\.png[^>]+width="1774" height="887"/g) || []).length, 2);
  assert.match(styles, /touch-action:\s*manipulation/);
  assert.match(styles, /\.site-header,\.hero-control,\.button-ghost,\.search-overlay \{ backdrop-filter:none; \}/);
  assert.match(styles, /\.brand img \{ width: 132px; height: auto; aspect-ratio: 2 \/ 1;/);
});

test("storefront searches owner catalogues without presenting price or stock claims", async () => {
  const html = await readFile(new URL("index.html", root), "utf8");
  const script = await readFile(new URL("app.js", root), "utf8");
  assert.match(html, /id="catalogueReferenceResults"/);
  assert.match(html, /price and availability are not implied/i);
  assert.match(script, /api\(`\/catalogue-references\?\$\{referenceParams\}`\)/);
  assert.match(script, /Catalogue applications/);
  assert.doesNotMatch(script.match(/function referenceCard[\s\S]*?\n\}/)?.[0] || "", /formatMoney|Available|Add to cart/);
});
