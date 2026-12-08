import { createServer } from "node:https";
import { readFileSync } from "node:fs";
import { generateKeyPairSync, sign } from "node:crypto";
import type { IncomingMessage, ServerResponse } from "node:http";

if (process.env.PLAYGROUND_BROWSER_ACCEPTANCE !== "1") throw new Error("Offline harness only");
const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
const token = "offline-mono-token";
const callback = "http://127.0.0.1:39177/__mono/webhook";
type Data = Record<string, unknown>;
let invoice: Data | undefined;
let subscription: Data | undefined;
const charges: Data[] = [];
const events = new Map<string, string>();
let invoiceCalls = 0, subscriptionCalls = 0, cancellationCalls = 0;
const start = "2026-12-08T12:00:00Z";
const paid = "2026-12-08T12:00:01Z";
const renewal = "2027-01-08T12:00:00Z";

function requireShape(condition: unknown): asserts condition {
  if (!condition) throw new Error("Invalid request contract");
}
function exactKeys(value: Data, keys: string[]) {
  return Object.keys(value).sort().join(",") === keys.sort().join(",");
}
async function read(req: IncomingMessage): Promise<Data> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    requireShape(size <= 65536);
    chunks.push(chunk);
  }
  const data = JSON.parse(Buffer.concat(chunks).toString("utf8"));
  requireShape(data && typeof data === "object" && !Array.isArray(data));
  return data;
}
function send(res: ServerResponse, status: number, data?: Data) {
  res.writeHead(status, { "Content-Type": "application/json" });
  res.end(data === undefined ? "" : JSON.stringify(data));
}
function record(name: string) {
  requireShape(invoice);
  events.set(name, JSON.stringify({ ...invoice, paymentInfo: { maskedPan: "synthetic-private-card" } }));
}
const server = createServer({
  cert: readFileSync(process.env.CREEM_EMULATOR_CERT!),
  key: readFileSync(process.env.CREEM_EMULATOR_KEY!)
}, async (req, res) => {
  try {
    const url = new URL(req.url ?? "/", "https://127.0.0.1:39179");
    const path = url.pathname;
    if (path === "/health" && req.method === "GET") return send(res, 200, { status: "ok" });
    if (req.headers["x-token"] !== token) return send(res, 401, { error: "Unauthorized" });
    if (path === "/api/merchant/pubkey" && req.method === "GET") {
      return send(res, 200, { key: Buffer.from(publicKey.export({ type: "spki", format: "pem" })).toString("base64") });
    }
    if (path === "/api/merchant/invoice/create" && req.method === "POST") {
      const data = await read(req);
      requireShape(exactKeys(data, ["amount", "ccy", "merchantPaymInfo", "paymentType"]));
      const info = data.merchantPaymInfo as Data;
      requireShape(!invoice && data.amount === 4200 && data.ccy === 980 && data.paymentType === "debit" &&
        info && exactKeys(info, ["reference"]) && typeof info.reference === "string" && /^[a-zA-Z0-9_-]{1,128}$/.test(info.reference));
      invoiceCalls++;
      invoice = { invoiceId: "invoice_test", reference: info.reference, amount: data.amount, ccy: data.ccy,
        status: "created", finalAmount: 0, createdDate: start, modifiedDate: start };
      record("created");
      return send(res, 200, { invoiceId: invoice.invoiceId, pageUrl: "https://pay.mbnk.biz/invoice_test" });
    }
    if (path === "/api/merchant/invoice/status" && req.method === "GET") {
      if (!invoice || url.searchParams.get("invoiceId") !== invoice.invoiceId) return send(res, 404, { error: "Unknown invoice" });
      return send(res, 200, invoice);
    }
    if (path === "/api/merchant/subscription/create" && req.method === "POST") {
      const data = await read(req);
      requireShape(!subscription && exactKeys(data, ["amount", "ccy", "interval"]) &&
        data.amount === 4200 && data.ccy === 980 && data.interval === "1m");
      subscriptionCalls++;
      subscription = { subscriptionId: "s2_test", status: "created", amount: data.amount, ccy: data.ccy, interval: data.interval };
      return send(res, 200, { subscriptionId: subscription.subscriptionId, pageUrl: "https://pay.mbnk.biz/s2_test" });
    }
    if (path === "/api/merchant/subscription/status" && req.method === "GET") {
      if (!subscription || url.searchParams.get("subscriptionId") !== subscription.subscriptionId) return send(res, 404, { error: "Unknown subscription" });
      return send(res, 200, subscription);
    }
    if (path === "/api/merchant/subscription/payments" && req.method === "GET") {
      requireShape(subscription && url.searchParams.get("subscriptionId") === subscription.subscriptionId);
      const page = Number(url.searchParams.get("page"));
      const limit = Number(url.searchParams.get("limit"));
      const from = Date.parse(url.searchParams.get("dateFrom") ?? "");
      const to = url.searchParams.has("dateTo") ? Date.parse(url.searchParams.get("dateTo")!) : Infinity;
      requireShape(Number.isInteger(page) && page > 0 && Number.isInteger(limit) && limit > 0 && limit <= 100 &&
        Number.isFinite(from) && to >= from);
      const filtered = charges.filter(charge => Date.parse(String(charge.chargedAt)) >= from && Date.parse(String(charge.chargedAt)) <= to);
      // This shape is provisional community SDK evidence, not an official OpenAPI contract.
      return send(res, 200, { payments: filtered.slice((page - 1) * limit, page * limit),
        pagination: { currentPage: page, totalPages: Math.ceil(filtered.length / limit), totalItems: filtered.length, itemsPerPage: limit } });
    }
    if (path === "/api/merchant/subscription/edit" && req.method === "POST") {
      const data = await read(req);
      requireShape(subscription && subscription.status === "active" && exactKeys(data, ["subscriptionId", "action"]) &&
        data.subscriptionId === subscription.subscriptionId && data.action === "cancel");
      cancellationCalls++;
      subscription = { ...subscription, status: "cancelled" };
      return send(res, 200);
    }
    if (path === "/__control/state" && req.method === "GET") {
      return send(res, 200, { invoice, subscription, invoiceCalls, subscriptionCalls, cancellationCalls, chargeCount: charges.length });
    }
    if (path === "/__control/pay" && req.method === "POST") {
      requireShape(invoice?.status === "created");
      invoice = { ...invoice, status: "success", finalAmount: 4200, modifiedDate: paid };
      record("paid");
      return send(res, 200, { status: "ok" });
    }
    if (path === "/__control/deliver" && req.method === "POST") {
      const data = await read(req);
      const body = events.get(String(data.event));
      requireShape(body);
      const signature = data.valid === false ? "invalid" : sign("sha256", Buffer.from(body), privateKey).toString("base64");
      const response = await fetch(callback, { method: "POST", redirect: "error", signal: AbortSignal.timeout(10000),
        headers: { "Content-Type": "application/json", "X-Sign": signature }, body });
      await response.arrayBuffer();
      return send(res, 200, { status: response.status });
    }
    if (path === "/__control/activate" && req.method === "POST") {
      requireShape(subscription?.status === "created");
      subscription = { ...subscription, status: "active", nextChargeDate: renewal, summary: { totalPaid: 1, totalFailed: 0 } };
      charges.push({ amount: 4200, ccy: 980, status: "success", chargedAt: start });
      return send(res, 200, { status: "ok" });
    }
    if (path === "/__control/renew" && req.method === "POST") {
      requireShape(subscription?.status === "active" && charges.length === 1);
      charges.push({ amount: 4200, ccy: 980, status: "success", chargedAt: renewal });
      subscription = { ...subscription, nextChargeDate: "2027-02-08T12:00:00Z", summary: { totalPaid: 2, totalFailed: 0 } };
      return send(res, 200, { status: "ok" });
    }
    return send(res, 404, { error: "Unsupported endpoint" });
  } catch {
    return send(res, 400, { error: "Invalid emulator request or state" });
  }
});
server.listen(39179, "127.0.0.1", () => console.log("Mono emulator ready on loopback TLS"));
