require "action_dispatch/testing/integration"
require "base64"
require "nokogiri"

abort "Acceptance script requires RAILS_ENV=test" unless Rails.env.test?

def check(condition, message)
  abort message unless condition
end

session = ActionDispatch::Integration::Session.new(Rails.application)
session.host! "localhost"
ENV.delete("CREEM_SANDBOX")
session.get("/")
check(session.response.status == 200 && session.response.body.include?("Local simulation only"), "Default fake dashboard failed")
session.post("/webhooks/creem", params: "{}")
check(session.response.status == 503, "Disabled endpoint accepted webhook")

ENV.update(
  "CREEM_SANDBOX" => "1", "CREEM_API_KEY" => "offline-test", "CREEM_WEBHOOK_SECRET" => "offline-secret",
  "CREEM_PRODUCT_ID" => "prod_test", "CREEM_AMOUNT_MINOR" => "1000", "CREEM_CURRENCY" => "EUR",
  "PLAYGROUND_PASSWORD" => "offline-password-123"
)
ActiveRecord::Migration.verbose = false
ActiveRecord::MigrationContext.new(Rails.root.join("../db/migrate").to_s).migrate
SandboxBilling.prepare!
SandboxBilling.prepare!

client = Chargeable::Creem::Client.new(api_key: "offline-test", mode: :test)
def client.create_checkout(product_id:, request_id:, customer_id: nil)
  raise "Unexpected checkout request" unless product_id == "prod_test" && request_id && customer_id.nil?

  { "id" => "ch_test", "mode" => "test", "status" => "pending", "checkout_url" => "https://checkout.creem.io/ch_test" }
end
adapter = Chargeable::Creem::Adapter.new(client: client, account_key: SandboxBilling::ACCOUNT_KEY, webhook_secret: "offline-secret")
SandboxBilling.define_singleton_method(:adapter) { adapter }

auth = { "Authorization" => "Basic #{Base64.strict_encode64("playground:offline-password-123")}" }
session.get("/")
check(session.response.status == 401, "Sandbox dashboard must require authentication")
session.post("/sandbox/checkout", params: { request_id: SecureRandom.uuid })
check(session.response.status == 401 && Chargeable::Checkout::Attempt.count.zero?, "Unauthenticated checkout was accepted")
session.get("/", headers: auth)
check(session.response.status == 200, "Authenticated dashboard failed")
request_id = Nokogiri::HTML(session.response.body).at_css('input[name="request_id"]')&.[]("value")
check(request_id, "Missing checkout form request ID")
session.post("/sandbox/checkout", params: { request_id: request_id }, headers: auth)
check(session.response.status == 303 && session.response.location == "https://checkout.creem.io/ch_test", "Hosted redirect failed")
check(Chargeable::Checkout::Attempt.find_by!(request_id: request_id).status == :pending, "Attempt not persisted")
session.post("/sandbox/checkout", params: { request_id: request_id }, headers: auth)
check(session.response.status == 409 && Chargeable::Checkout::Attempt.count == 1, "Repeated checkout was not blocked")

def deliver(session, event, valid: true)
  body = JSON.generate(event)
  signature = valid ? OpenSSL::HMAC.hexdigest("SHA256", "offline-secret", body) : "a" * 64
  session.post("/webhooks/creem", params: body, headers: { "Content-Type" => "application/json", "creem-signature" => signature })
  session.response.status
end

paid = { id: "evt_paid", eventType: "subscription.paid", created_at: 1728734327355, object: {
  id: "sub_test", status: "active", customer: { id: "cust_test" }, product: { id: "prod_test" },
  last_transaction_id: "tran_test", current_period_start_date: "2024-10-12T11:58:38Z", current_period_end_date: "2024-11-12T11:58:38Z"
} }
completion = { id: "evt_checkout", eventType: "checkout.completed", created_at: 1728734325927, object: {
  id: "ch_test", mode: "test", status: "completed", request_id: request_id,
  customer: { id: "cust_test", email: "private@example.test" }, product: { id: "prod_test" },
  order: { id: "ord_test", customer: "cust_test", product: "prod_test", amount: 1000, currency: "EUR", status: "paid", type: "recurring" },
  subscription: { id: "sub_test", customer: "cust_test", product: "prod_test", status: "active" }
} }
check(deliver(session, completion, valid: false) == 401 && Chargeable::Webhooks::Receipt.count.zero?, "Invalid signature accepted")
check(deliver(session, paid) == 503 && Chargeable::Webhooks::Receipt.count == 1, "Early paid receipt not retained")
check(deliver(session, completion) == 200, "Checkout completion failed")
check(Chargeable::Subscriptions::Subscription.find_by!(external_id: "sub_test").status == "awaiting_payment", "Premature activation")
check(deliver(session, paid) == 200, "Paid event replay failed")
check(deliver(session, paid) == 200 && Chargeable::Webhooks::Receipt.count == 2, "Duplicate receipt handling failed")
check(Chargeable::Subscriptions::Subscription.find_by!(external_id: "sub_test").status == "active", "Subscription not active")
session.get("/", headers: auth)
check(session.response.status == 200 && session.response.body.include?("sub_test") && session.response.body.include?("active") && !session.response.body.include?("private@example.test"), "Dashboard status or privacy check failed")
cancel = { id: "evt_cancel", eventType: "subscription.canceled", created_at: 1728734337932, object: {
  id: "sub_test", status: "canceled", customer: { id: "cust_test" }, product: { id: "prod_test" }, canceled_at: "2024-10-12T11:58:57Z"
} }
check(deliver(session, cancel) == 200, "Cancellation failed")
check(Chargeable::Subscriptions::Subscription.find_by!(external_id: "sub_test").status == "canceled", "Cancellation not persisted")
puts "PASS: sandbox HTTP checkout, signed receipts, replay, renewal state and cancellation (offline)"
