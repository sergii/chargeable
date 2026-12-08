import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import { chromium } from "playwright";

const base = process.env.PLAYGROUND_ACCEPTANCE_URL;
assert.match(base ?? "", /^http:\/\/127\.0\.0\.1:\d+$/);
const expectedHosted = "https://checkout.creem.io/ch_test";
const hostedFixture = base + "/__offline_hosted_checkout";
const browser = await chromium.launch({ headless: true });
try {
  const context = await browser.newContext({
    httpCredentials: { username: "playground", password: "offline-password-123", origin: base },
    serviceWorkers: "block"
  });
  // The test-only Rack wrapper rewrites the verified 303 to a loopback fixture.
  await context.route("**/*", route => {
    return new URL(route.request().url()).origin === base ? route.continue() : route.abort();
  });

  const page = await context.newPage();
  page.setDefaultTimeout(10000);
  const anonymous = await fetch(base + "/");
  assert.equal(anonymous.status, 401);
  await page.goto(base);
  await page.getByRole("heading", { name: "Chargeable Playground" }).waitFor();
  const requestId = await page.locator('input[name="request_id"]').inputValue();
  assert.match(requestId, /^[0-9a-f-]{36}$/);
  assert.ok(await page.locator('input[name="authenticity_token"]').inputValue());

  // Authenticated but missing CSRF token must fail before transport.
  const invalidPost = await fetch(base + "/sandbox/checkout", {
    method: "POST",
    headers: { Authorization: "Basic " + Buffer.from("playground:offline-password-123").toString("base64") },
    body: new URLSearchParams({ request_id: requestId })
  });
  assert.ok(invalidPost.status >= 400);
  const redirectPromise = page.waitForResponse(response =>
    response.request().method() === "POST" && response.url() === base + "/sandbox/checkout"
  );
  await page.getByRole("button", { name: "Open test checkout" }).click();
  const redirect = await redirectPromise;
  assert.equal(redirect.status(), 303);
  assert.equal(redirect.headers()["x-offline-original-location"], expectedHosted);
  assert.equal(redirect.headers().location, "/__offline_hosted_checkout");
  await page.waitForURL(hostedFixture);
  await page.getByRole("heading", { name: "Offline hosted checkout fixture" }).waitFor();

  await page.goto(base);
  await page.getByRole("row").filter({ hasText: requestId }).filter({ hasText: "pending" }).waitFor();

  async function deliver(event, valid = true) {
    const body = JSON.stringify(event);
    const signature = valid ? createHmac("sha256", "offline-secret").update(body).digest("hex") : "a".repeat(64);
    const response = await fetch(base + "/webhooks/creem", {
      method: "POST", headers: { "Content-Type": "application/json", "creem-signature": signature }, body
    });
    return response.status;
  }

  const paid = { id: "evt_paid", eventType: "subscription.paid", created_at: 1728734327355, object: {
    id: "sub_test", status: "active", customer: { id: "cust_test" }, product: { id: "prod_test" },
    last_transaction_id: "tran_test", current_period_start_date: "2024-10-12T11:58:38Z", current_period_end_date: "2024-11-12T11:58:38Z"
  } };
  const completion = { id: "evt_checkout", eventType: "checkout.completed", created_at: 1728734325927, object: {
    id: "ch_test", mode: "test", status: "completed", request_id: requestId,
    customer: { id: "cust_test", email: "private@example.test" }, product: { id: "prod_test" },
    order: { id: "ord_test", customer: "cust_test", product: "prod_test", amount: 1000, currency: "EUR", status: "paid", type: "recurring" },
    subscription: { id: "sub_test", customer: "cust_test", product: "prod_test", status: "active" }
  } };
  assert.equal(await deliver(completion, false), 401);
  assert.equal(await deliver(paid), 503);
  assert.equal(await deliver(completion), 200);
  await page.reload();
  await page.getByRole("row").filter({ hasText: requestId }).filter({ hasText: "correlated" }).waitFor();
  await page.getByRole("row").filter({ hasText: "sub_test" }).filter({ hasText: "awaiting_payment" }).waitFor();
  assert.equal(await deliver(paid), 200);
  assert.equal(await deliver(paid), 200);
  await page.reload();
  await page.getByRole("row").filter({ hasText: "sub_test" }).filter({ hasText: "active" }).waitFor();
  assert.equal(await page.getByRole("row").filter({ hasText: "evt_paid" }).count(), 1);
  assert.ok(!(await page.locator("body").innerText()).includes("private@example.test"));

  const cancellation = { id: "evt_cancel", eventType: "subscription.canceled", created_at: 1728734337932, object: {
    id: "sub_test", status: "canceled", customer: { id: "cust_test" }, product: { id: "prod_test" }, canceled_at: "2024-10-12T11:58:57Z"
  } };
  assert.equal(await deliver(cancellation), 200);
  await page.reload();
  await page.getByRole("row").filter({ hasText: "sub_test" }).filter({ hasText: "canceled" }).waitFor();
  console.log("PASS: real Chromium browser, CSRF, hosted redirect fixture, signed HTTP events, deduplication and cancellation");
} finally {
  await browser.close();
}
