const root = document.querySelector(".order-status-page");
const panel = document.querySelector("#orderStatus");
const orderNumber = root?.dataset.orderNumber;
const escapeHtml = value => String(value ?? "").replace(/[&<>'"]/g, character => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "'": "&#39;", '"': "&quot;" })[character]);
const money = value => new Intl.NumberFormat("en-NG", { style: "currency", currency: value.currency }).format(value.amountMinor / 100);
const statusText = value => ({ pending_payment: "Payment pending", paid: "Paid", processing: "Processing", ready_for_pickup: "Ready for pickup", shipped: "Shipped", delivered: "Delivered", cancelled: "Cancelled", refunded: "Refunded" })[value] || value;
const shipmentText = value => ({ pending: "Pending", ready: "Ready for collection", collected: "Collected", in_transit: "In transit", delivered: "Delivered", returned: "Returned", cancelled: "Cancelled" })[value] || value;
const paymentText = value => ({ initiated: "Initiated", pending: "Pending", successful: "Paid", failed: "Failed", cancelled: "Cancelled", partially_refunded: "Partially refunded", refunded: "Refunded" })[value] || value;
const dateTime = value => value ? new Intl.DateTimeFormat("en-NG", { dateStyle: "medium", timeStyle: "short" }).format(new Date(value)) : "—";
const progressStatuses = ["pending_payment", "paid", "processing", "shipped", "delivered"];
let refreshTimer;

function progress(order) {
  if (["cancelled", "refunded", "ready_for_pickup"].includes(order.status)) return "";
  const current = progressStatuses.indexOf(order.status);
  return `<ol class="order-progress" aria-label="Order progress">${progressStatuses.map((status, index) => `<li class="${index < current ? "complete" : index === current ? "current" : ""}"${index === current ? ' aria-current="step"' : ""}>${escapeHtml(statusText(status))}</li>`).join("")}</ol>`;
}

function renderOrder(order) {
  const delivery = order.deliveryMethod ? `<section class="order-fulfilment"><h3>Delivery</h3><p><strong>${escapeHtml(order.deliveryMethod.name)}</strong>${order.deliveryMethod.description ? `<br>${escapeHtml(order.deliveryMethod.description)}` : ""}</p></section>` : "";
  const payment = order.payment ? `<section class="order-fulfilment"><h3>Payment</h3><p><strong>${escapeHtml(paymentText(order.payment.status))}</strong>${order.payment.paidAt ? `<br>Confirmed ${escapeHtml(dateTime(order.payment.paidAt))}` : ""}</p></section>` : "";
  const shipment = order.shipment ? `<section class="order-fulfilment"><h3>Shipment</h3><dl><div><dt>Status</dt><dd>${escapeHtml(shipmentText(order.shipment.status))}</dd></div>${order.shipment.carrier ? `<div><dt>Carrier</dt><dd>${escapeHtml(order.shipment.carrier)}</dd></div>` : ""}${order.shipment.trackingNumber ? `<div><dt>Tracking number</dt><dd><code>${escapeHtml(order.shipment.trackingNumber)}</code></dd></div>` : ""}${order.shipment.shippedAt ? `<div><dt>Dispatched</dt><dd>${escapeHtml(dateTime(order.shipment.shippedAt))}</dd></div>` : ""}${order.shipment.deliveredAt ? `<div><dt>Delivered</dt><dd>${escapeHtml(dateTime(order.shipment.deliveredAt))}</dd></div>` : ""}</dl></section>` : "";
  panel.innerHTML = `<div class="order-status-heading"><div><small>Current status</small><h2>${escapeHtml(statusText(order.status))}</h2></div><strong>${money(order.total)}</strong></div>${progress(order)}<div class="order-lines">${order.items.map(item => `<div><span>${escapeHtml(item.name)} <small>× ${item.quantity}</small></span><strong>${money(item.lineTotal)}</strong></div>`).join("")}</div><dl class="order-totals"><div><dt>Subtotal</dt><dd>${money(order.subtotal)}</dd></div><div><dt>Delivery</dt><dd>${money(order.delivery)}</dd></div>${order.discount.amountMinor ? `<div><dt>Discount</dt><dd>−${money(order.discount)}</dd></div>` : ""}<div><dt>Total</dt><dd>${money(order.total)}</dd></div></dl><div class="order-fulfilment-grid">${payment}${delivery}${shipment}</div><div class="order-status-footer"><p>Placed ${escapeHtml(dateTime(order.placedAt))}<br><small>Last updated ${escapeHtml(dateTime(order.updatedAt))}</small></p><button class="button button-secondary" id="refreshOrder" type="button">Refresh status</button></div>`;
  document.querySelector("#refreshOrder")?.addEventListener("click", () => loadOrder(true));
  clearTimeout(refreshTimer);
  if (!["delivered", "cancelled", "refunded"].includes(order.status)) refreshTimer = setTimeout(() => { if (document.visibilityState === "visible") loadOrder(); }, 30_000);
}

async function loadOrder(announced = false) {
  if (announced) panel.setAttribute("aria-busy", "true");
  try {
    const response = await fetch(`/v1/orders/${encodeURIComponent(orderNumber)}`, { credentials: "same-origin", headers: { Accept: "application/json" } });
    const order = await response.json();
    if (!response.ok) throw new Error(order.detail || "Order access failed.");
    renderOrder(order);
  } catch (error) {
    clearTimeout(refreshTimer);
    panel.innerHTML = `<h2>We could not open this order</h2><p>${escapeHtml(error.message)}</p><a class="button button-secondary" href="/#support">Contact FIAA</a>`;
  } finally { panel.removeAttribute("aria-busy"); }
}

loadOrder();
