import { createServer } from "node:https";
import { readFileSync } from "node:fs";
import { createHmac } from "node:crypto";
import type { IncomingMessage, ServerResponse } from "node:http";
import Ajv from "ajv";

type ObjectData = Record<string, unknown>;
type EventType = "checkout.completed" | "subscription.paid" | "subscription.canceled";

const port = 39178;
const key = "offline-test";
const webhookSecret = "offline-secret";
const webhook = "http://127.0.0.1:39177/webhooks/creem";
if (process.env.PLAYGROUND_BROWSER_ACCEPTANCE !== "1") throw new Error("Offline harness only");
const contract = JSON.parse(readFileSync(new URL("./creem-contract.json", import.meta.url), "utf8"));
const ajv = new Ajv({ strict: false, validateFormats: false, allErrors: true });
// OpenAPI nullable can decorate an allOf/ref; JSON Schema requires an explicit union.
function jsonSchema(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(jsonSchema);
  if (!value || typeof value !== "object") return value;
  const node = value as ObjectData;
  const result = Object.fromEntries(Object.entries(node).filter(([key]) => key !== "nullable").map(([key, child]) => [key, jsonSchema(child)]));
  return node.nullable === true ? { anyOf: [result, { type: "null" }] } : result;
}
ajv.addSchema({ components: jsonSchema(contract.components) }, "urn:creem:contract");

function validate(name: string, value: unknown): boolean {
  const check = ajv.getSchema("urn:creem:contract#/components/schemas/" + name);
  if (!check) throw new Error("Missing schema: " + name);
  if (!check(value)) {
    console.error("Schema violation", name, JSON.stringify(check.errors));
    return false;
  }
  return true;
}

function checked(name: string, value: ObjectData): ObjectData {
  if (!validate(name, value)) throw new Error("Emulator response violates upstream contract: " + name);
  return value;
}

const start = "2024-10-12T11:58:38.000Z";
const end = "2024-11-12T11:58:38.000Z";
const product = {
  id: "prod_test", mode: "test", object: "product", name: "Emulator monthly", description: "Synthetic test product",
  price: 1000, currency: "EUR", billing_type: "recurring", billing_period: "every-month",
  status: "active", tax_mode: "inclusive", tax_category: "saas", external_id: null, metadata: null,
  created_at: start, updated_at: start
};
const customer = {
  id: "cust_test", mode: "test", object: "customer", email: "private@example.test", country: "NL", name: "Synthetic customer",
  created_at: start, updated_at: start
};
const events = new Map<string, string>();
let checkout: ObjectData | undefined;
let subscription: ObjectData | undefined;
let clock = Date.parse(start);
let renewal = 0;
let checkoutCalls = 0;

function record(id: string, type: EventType, object: ObjectData) {
  const schemas = {
    "checkout.completed": "WebhookCheckoutCompletedEventEntity",
    "subscription.paid": "WebhookSubscriptionPaidEventEntity",
    "subscription.canceled": "WebhookSubscriptionCanceledEventEntity"
  };
  const event = checked(schemas[type], { id, eventType: type, created_at: ++clock, object });
  events.set(id, JSON.stringify(event));
}

function complete() {
  if (!checkout || checkout.status !== "pending") throw new Error("No pending checkout");
  subscription = {
    id: "sub_test", mode: "test", object: "subscription", product, customer,
    collection_method: "charge_automatically", status: "active", last_transaction_id: "tran_test",
    current_period_start_date: start, current_period_end_date: end, canceled_at: null, created_at: start, updated_at: start
  };
  checkout = checked("CheckoutEntity", { ...checkout, status: "completed", product, customer, subscription,
    order: { id: "ord_test", mode: "test", object: "order", customer: customer.id, product: product.id,
      transaction: "tran_test", amount: 1000, amount_due: 1000, amount_paid: 1000, currency: "EUR",
      status: "paid", type: "recurring", created_at: start, updated_at: start }
  });
  record("evt_checkout", "checkout.completed", checkout);
  record("evt_paid", "subscription.paid", subscription);
}

function renew() {
  if (!subscription || subscription.status !== "active" || renewal !== 0) throw new Error("No renewable subscription");
  renewal++;
  subscription = { ...subscription, last_transaction_id: "tran_renewal",
    current_period_start_date: end, current_period_end_date: "2024-12-12T11:58:38.000Z", updated_at: end };
  clock = Date.parse(end);
  record("evt_renewal", "subscription.paid", subscription);
}

function cancel() {
  if (!subscription || subscription.status !== "active") throw new Error("No active subscription");
  subscription = { ...subscription, status: "canceled", canceled_at: new Date(++clock).toISOString() };
  record("evt_cancel", "subscription.canceled", subscription);
}

async function read(req: IncomingMessage): Promise<ObjectData> {
  const chunks: Buffer[] = [];
  let length = 0;
  for await (const chunk of req) {
    length += chunk.length;
    if (length > 65536) throw new Error("Request too large");
    chunks.push(chunk);
  }
  const value: unknown = JSON.parse(Buffer.concat(chunks).toString("utf8"));
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("Expected object");
  return value as ObjectData;
}

function send(res: ServerResponse, status: number, data: ObjectData) {
  res.writeHead(status, { "Content-Type": "application/json" });
  res.end(JSON.stringify(data));
}

const server = createServer({
  cert: readFileSync(process.env.CREEM_EMULATOR_CERT!),
  key: readFileSync(process.env.CREEM_EMULATOR_KEY!)
}, async (req, res) => {
  try {
    if (req.url === "/health" && req.method === "GET") return send(res, 200, { status: "ok" });
    if (req.headers["x-api-key"] !== key) return send(res, 401, { error: "Unauthorized" });
    if (req.method === "POST" && req.url === "/v1/checkouts") {
      const payload = await read(req);
      if (!validate("CreateCheckoutRequest", payload) || typeof payload.request_id !== "string" || !payload.request_id ||
          Object.keys(payload).some(field => !["product_id", "request_id", "customer"].includes(field))) {
        return send(res, 400, { error: "Invalid or unsupported request" });
      }
      if (payload.product_id !== product.id) return send(res, 404, { error: "Unknown product" });
      if (payload.customer && (payload.customer as ObjectData).id !== customer.id) return send(res, 404, { error: "Unknown customer" });
      checkoutCalls++;
      if (checkout) return send(res, 409, { error: "Emulator supports one checkout per run" });
      checkout = checked("CheckoutEntity", { id: "ch_test", mode: "test", object: "checkout", status: "pending",
        request_id: payload.request_id, product: product.id, checkout_url: "https://checkout.creem.io/ch_test", units: 1 });
      return send(res, 200, checkout);
    }
    if (req.method === "GET" && req.url === "/__control/state") {
      return send(res, 200, { checkout, subscription, checkoutCalls, eventIds: [...events.keys()] });
    }
    if (req.method === "POST" && req.url === "/__control/complete") {
      complete();
      return send(res, 200, { eventIds: [...events.keys()] });
    }
    if (req.method === "POST" && req.url === "/__control/renew") {
      renew();
      return send(res, 200, { eventIds: [...events.keys()] });
    }
    if (req.method === "POST" && req.url === "/__control/cancel") {
      cancel();
      return send(res, 200, { eventIds: [...events.keys()] });
    }
    if (req.method === "POST" && req.url === "/__control/deliver") {
      const input = await read(req);
      const body = typeof input.id === "string" ? events.get(input.id) : undefined;
      if (!body) return send(res, 404, { error: "Unknown event" });
      const signature = input.valid === false ? "a".repeat(64) : createHmac("sha256", webhookSecret).update(body).digest("hex");
      const delivery = await fetch(webhook, { method: "POST", redirect: "error",
        signal: AbortSignal.timeout(10000), headers: { "Content-Type": "application/json", "creem-signature": signature }, body });
      await delivery.arrayBuffer();
      return send(res, 200, { status: delivery.status });
    }
    return send(res, 404, { error: "Unsupported endpoint" });
  } catch (error) {
    console.error(error instanceof Error ? error.message : "Emulator failure");
    return send(res, 500, { error: "Emulator failure" });
  }
});
server.listen(port, "127.0.0.1", () => console.log("Creem emulator ready on loopback TLS"));
