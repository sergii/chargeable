import assert from "node:assert/strict";
import { chromium } from "playwright";

const base = process.env.PLAYGROUND_ACCEPTANCE_URL;
assert.match(base ?? "", /^http:\/\/127\.0\.0\.1:\d+$/);
const expectedHosted = "https://checkout.creem.io/ch_test";
const hostedFixture = base + "/__offline_hosted_checkout";
async function control(path, body) {
  const response = await fetch("https://127.0.0.1:39178/__control/" + path, {
    method: body === undefined ? "GET" : "POST",
    headers: { "x-api-key": "offline-test", "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body)
  });
  assert.equal(response.status, 200, "Emulator control failed: " + path);
  return response.json();
}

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
  assert.equal((await control("state")).checkoutCalls, 0);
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

  const pending = await control("state");
  assert.equal(pending.checkoutCalls, 1);
  assert.equal(pending.checkout.request_id, requestId);
  assert.equal(pending.checkout.status, "pending");

  await control("complete", {});
  async function deliver(id, valid = true) {
    return (await control("deliver", { id, valid })).status;
  }
  assert.equal(await deliver("evt_checkout", false), 401);
  assert.equal(await deliver("evt_paid"), 503);
  assert.equal(await deliver("evt_checkout"), 200);
  await page.reload();
  await page.getByRole("row").filter({ hasText: requestId }).filter({ hasText: "correlated" }).waitFor();
  await page.getByRole("row").filter({ hasText: "sub_test" }).filter({ hasText: "awaiting_payment" }).waitFor();
  assert.equal(await deliver("evt_paid"), 200);
  assert.equal(await deliver("evt_paid"), 200);
  await page.reload();
  await page.getByRole("row").filter({ hasText: "sub_test" }).filter({ hasText: "active" }).waitFor();
  assert.equal(await page.getByRole("row").filter({ hasText: "evt_paid" }).count(), 1);
  assert.ok(!(await page.locator("body").innerText()).includes("private@example.test"));

  await control("renew", {});
  assert.equal(await deliver("evt_renewal"), 200);
  await page.reload();
  await page.getByRole("row").filter({ hasText: "sub_test" }).filter({ hasText: "2024-12-12" }).waitFor();

  await control("cancel", {});
  assert.equal(await deliver("evt_cancel"), 200);
  await page.reload();
  await page.getByRole("row").filter({ hasText: "sub_test" }).filter({ hasText: "canceled" }).waitFor();
  console.log("PASS: real Chromium, independent TLS Creem API emulator, signed webhooks, renewal, deduplication and cancellation");
} finally {
  await browser.close();
}
