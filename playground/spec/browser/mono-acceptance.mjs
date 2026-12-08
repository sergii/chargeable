import assert from "node:assert/strict";
import { chromium } from "playwright";

const base = process.env.PLAYGROUND_ACCEPTANCE_URL;
assert.equal(base, "http://127.0.0.1:39177");
const emulator = "https://127.0.0.1:39179";
const authorization = "Basic " + Buffer.from("playground:offline-password-123").toString("base64");

async function control(path, body) {
  const response = await fetch(emulator + "/__control/" + path, {
    method: body === undefined ? "GET" : "POST",
    headers: { "X-Token": "offline-mono-token", "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body), signal: AbortSignal.timeout(15000)
  });
  assert.equal(response.status, 200, "Mono control failed: " + path);
  return response.json();
}
async function read(path) {
  const response = await fetch(base + path, { headers: { Authorization: authorization }, signal: AbortSignal.timeout(15000) });
  assert.equal(response.status, 200, "Mono Playground read failed: " + path);
  return response.json();
}

const browser = await chromium.launch({ headless: true });
try {
  const context = await browser.newContext({
    httpCredentials: { username: "playground", password: "offline-password-123", origin: base },
    serviceWorkers: "block"
  });
  await context.route("**/*", route => new URL(route.request().url()).origin === base ? route.continue() : route.abort());
  const page = await context.newPage();
  page.setDefaultTimeout(10000);
  assert.equal((await fetch(base + "/__mono")).status, 401);
  assert.equal((await fetch(emulator + "/api/merchant/pubkey")).status, 401);
  await page.goto(base + "/__mono");
  await page.getByRole("heading", { name: "Mono Offline Playground" }).waitFor();

  const invalid = await fetch(base + "/__mono/checkout", {
    method: "POST", headers: { Authorization: authorization },
    body: new URLSearchParams({ kind: "once", request_id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa" })
  });
  assert.ok(invalid.status >= 400);
  assert.equal((await control("state")).invoiceCalls, 0);

  async function checkout(button, hosted) {
    const redirected = page.waitForResponse(response =>
      response.request().method() === "POST" && response.url() === base + "/__mono/checkout");
    await page.getByRole("button", { name: button }).click();
    const response = await redirected;
    assert.equal(response.status(), 303);
    assert.equal(response.headers()["x-offline-original-location"], hosted);
    await page.waitForURL(base + "/__offline_hosted_checkout");
    await page.getByRole("heading", { name: "Offline hosted checkout fixture" }).waitFor();
    await page.goto(base + "/__mono");
  }

  await checkout("Open one-time checkout", "https://pay.mbnk.biz/invoice_test");
  let invoiceRow = page.getByRole("row").filter({ hasText: "invoice_test" });
  await invoiceRow.getByText("unconfirmed", { exact: true }).waitFor();
  assert.equal((await control("state")).invoiceCalls, 1);

  async function deliver(event, valid = true) {
    return (await control("deliver", { event, valid })).status;
  }
  assert.equal(await deliver("created", false), 401);
  await page.reload();
  assert.equal(await page.locator("#receipt-count").innerText(), "0");
  assert.equal(await deliver("created"), 200);
  await page.reload();
  await invoiceRow.getByRole("cell", { name: "pending", exact: true }).first().waitFor();
  // Checkout status is pending too; the payment cell must independently be pending.
  assert.equal(await invoiceRow.getByRole("cell").nth(3).innerText(), "pending");
  await control("pay", {});
  assert.equal(await deliver("paid"), 200);
  assert.equal(await deliver("paid"), 200);
  assert.equal(await deliver("created"), 200);
  await page.reload();
  await invoiceRow.getByText("paid", { exact: true }).waitFor();
  assert.equal(await page.locator("#receipt-count").innerText(), "2");
  assert.ok(!(await page.locator("body").innerText()).includes("synthetic-private-card"));

  await checkout("Open monthly checkout", "https://pay.mbnk.biz/s2_test");
  assert.equal((await control("state")).subscriptionCalls, 1);
  let result = await read("/__mono/schedule");
  assert.equal(result.schedule.provider_status, "created");
  assert.equal(result.paid_periods, 0);
  await control("activate", {});
  result = await read("/__mono/schedule");
  assert.equal(result.schedule.provider_status, "active");
  assert.equal(result.paid_periods, 0);
  await control("renew", {});
  const first = await read("/__mono/history?page=1");
  const second = await read("/__mono/history?page=2");
  assert.equal(first.total_items, 2);
  assert.equal(first.total_pages, 2);
  assert.equal(second.current_page, 2);
  assert.equal(first.observations.length, 1);
  assert.equal(second.observations.length, 1);
  assert.notEqual(first.observations[0].charged_at, second.observations[0].charged_at);
  assert.equal((await read("/__mono/schedule")).paid_periods, 0);

  await page.getByRole("button", { name: "Cancel monthly schedule" }).click();
  await page.getByRole("row").filter({ hasText: "s2_test" }).getByText("confirmed", { exact: true }).waitFor();
  await page.getByRole("button", { name: "Cancel monthly schedule" }).click();
  await page.getByRole("row").filter({ hasText: "s2_test" }).getByText("confirmed", { exact: true }).waitFor();
  assert.equal((await control("state")).cancellationCalls, 1);
  assert.equal((await read("/__mono/schedule")).schedule.provider_status, "cancelled");
  console.log("PASS: real Chromium, Mono TLS API, ECDSA callbacks, reconciliation, replay, provisional paginated history and confirmed cancellation");
} finally {
  await browser.close();
}
