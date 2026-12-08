require "rails_helper"
require_relative "../support/contracts/subscription"

RSpec.describe Chargeable::Subscriptions do
  let(:client) { Chargeable::Creem::Client.new(api_key: "offline-test") }
  let(:adapter) { Chargeable::Creem::Adapter.new(client: client, account_key: "merchant", webhook_secret: "offline-secret") }
  let(:identity) { Chargeable::Customers::Identity.create!(reference: "account-1") }
  let(:product) { Chargeable::Catalog::Product.create!(key: "pro", name: "Pro") }
  let(:price) { product.prices.create!(key: "monthly", amount_minor: 1000, currency: "EUR", billing_interval: "month", interval_count: 1) }

  around do |example|
    ActiveRecord::Base.transaction(requires_new: true) do
      example.run
      raise ActiveRecord::Rollback
    end
  end

  def receive(type:, id:, object:, timestamp: 1728734325927, using: adapter)
    body = JSON.generate(id: id, eventType: type, created_at: timestamp, object: object)
    Chargeable::Webhooks.receive(adapter: using, raw_body: body, signature: OpenSSL::HMAC.hexdigest("SHA256", "offline-secret", body))
  end

  def correlated_attempt(order_type: "recurring", interval: "month", nested_customer: "cust_1")
    attempt = Chargeable::Checkout::Attempt.create!(
      identity: identity, price: price, provider: "creem", mode: "test", account_key: "merchant",
      request_id: "req_1", external_kind: "product", external_id: "prod_1",
      amount_minor: 1000, currency: "EUR", billing_interval: interval, interval_count: interval ? 1 : nil
    )
    receipt = receive(type: "checkout.completed", id: "evt_checkout", object: {
      id: "ch_1", status: "completed", mode: "test", request_id: "req_1",
      customer: { id: "cust_1" }, product: { id: "prod_1" },
      order: { id: "ord_1", customer: "cust_1", product: "prod_1", amount: 1000, currency: "EUR", status: "paid", type: order_type },
      subscription: { id: "sub_1", customer: nested_customer, product: "prod_1", status: "active" }
    })
    Chargeable::Checkout.correlate(receipt: receipt, adapter: adapter)
  end

  def paid(id: "evt_paid", timestamp: 1728734327355, start: "2024-10-12T11:58:38Z", ending: "2024-11-12T11:58:38Z", transaction: "tran_1", customer: "cust_1", product_id: "prod_1", using: adapter)
    receive(type: "subscription.paid", id: id, timestamp: timestamp, using: using, object: {
      id: "sub_1", status: "active", customer: { id: customer }, product: { id: product_id },
      last_transaction_id: transaction, current_period_start_date: start, current_period_end_date: ending
    })
  end

  def register(attempt = correlated_attempt)
    described_class.register(attempt: attempt, adapter: adapter)
  end

  def cancellation_receipt
    receive(type: "subscription.canceled", id: "evt_cancel", timestamp: 1728734337932, object: {
      id: "sub_1", status: "canceled", customer: { id: "cust_1" }, product: { id: "prod_1" }, canceled_at: "2024-10-12T11:58:57Z"
    })
  end

  it_behaves_like "a subscription"

  it "rejects mismatched nested identity and non-recurring orders" do
    expect { register(correlated_attempt(nested_customer: "cust_other")) }.to raise_error(described_class::LifecycleError)
  end

  it "rejects one-time local prices even if the provider reports a subscription" do
    expect { register(correlated_attempt(interval: nil)) }.to raise_error(described_class::LifecycleError)
  end

  it "rejects a one-time provider order" do
    expect { register(correlated_attempt(order_type: "onetime")) }.to raise_error(described_class::LifecycleError)
  end

  it "rejects wrong customer, product, malformed period and different merchant scope" do
    subscription = register
    other = Chargeable::Creem::Adapter.new(client: client, account_key: "other", webhook_secret: "offline-secret")
    [
      paid(id: "evt_wrong_customer", customer: "other"),
      paid(id: "evt_wrong_product", product_id: "other"),
      paid(id: "evt_wrong_period", ending: "2024-01-01T00:00:00Z"),
      paid(id: "evt_wrong_scope", using: other)
    ].each do |receipt|
      expect { described_class.apply(receipt: receipt, adapter: adapter) }.to raise_error(described_class::LifecycleError)
    end
    expect(subscription.reload.status).to eq("awaiting_payment")
  end

end
