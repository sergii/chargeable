require "rails_helper"

RSpec.describe Chargeable::Checkout do
  after do
    Chargeable::Checkout::Attempt.delete_all
    Chargeable::Webhooks::Receipt.delete_all
    Chargeable::Customers::ProviderMapping.delete_all
    Chargeable::Customers::Identity.delete_all
    Chargeable::Catalog::ProviderMapping.delete_all
    Chargeable::Catalog::Price.delete_all
    Chargeable::Catalog::Product.delete_all
  end

  let!(:identity) { Chargeable::Customers::Identity.create!(reference: "account-1") }
  let(:client) { instance_double(Chargeable::Creem::Client, mode: :test) }
  let(:adapter) { Chargeable::Creem::Adapter.new(client: client, account_key: "merchant", webhook_secret: "offline-secret") }
  let(:product) { Chargeable::Catalog::Product.create!(key: "pro", name: "Pro") }
  let(:price) { product.prices.create!(key: "pro-monthly", currency: "USD", amount_minor: 2900, billing_interval: "month", interval_count: 1) }

  def map(mode:, account_key:, external_id:)
    price.provider_mappings.create!(provider: "creem", mode: mode, account_key: account_key, external_kind: "product", external_id: external_id)
  end

  it "resolves the exact provider scope and creates a pending hosted checkout" do
    map(mode: "test", account_key: "merchant", external_id: "prod_test")
    map(mode: "production", account_key: "merchant", external_id: "prod_live")
    map(mode: "test", account_key: "other", external_id: "prod_other")
    expect(client).to receive(:create_checkout).with(product_id: "prod_test", request_id: "req-1").and_return(
      "id" => "ch_test", "mode" => "test", "status" => "pending", "checkout_url" => "https://checkout.creem.io/ch_test"
    )
    checkout = described_class.create(customer_reference: "account-1", price_key: price.key, adapter: adapter, request_id: "req-1")
    expect(checkout.status).to eq(:pending)
    expect(checkout.price_reference).to eq(price.key)
    expect(Chargeable::Checkout::Attempt.find_by!(request_id: "req-1")).to have_attributes(status: :pending, external_checkout_id: "ch_test", amount_minor: 2900, currency: "USD")
  end

  it "does not fall back to production or another merchant" do
    map(mode: "production", account_key: "merchant", external_id: "prod_live")
    map(mode: "test", account_key: "other", external_id: "prod_other")
    expect(client).not_to receive(:create_checkout)
    expect { described_class.create(customer_reference: "account-1", price_key: price.key, adapter: adapter) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "passes only the mapped customer in the exact checkout scope" do
    map(mode: "test", account_key: "merchant", external_id: "prod_test")
    identity.provider_mappings.create!(provider: "creem", mode: "production", account_key: "merchant", external_id: "cust_live")
    identity.provider_mappings.create!(provider: "creem", mode: "test", account_key: "other", external_id: "cust_other")
    identity.provider_mappings.create!(provider: "creem", mode: "test", account_key: "merchant", external_id: "cust_test")
    expect(client).to receive(:create_checkout).with(product_id: "prod_test", request_id: "req-1", customer_id: "cust_test").and_return(
      "id" => "ch_test", "mode" => "test", "status" => "pending", "checkout_url" => "https://checkout.creem.io/ch_test"
    )
    expect(described_class.create(customer_reference: identity.reference, price_key: price.key, adapter: adapter, request_id: "req-1").status).to eq(:pending)
  end

  it "allows a new customer without using mappings from other scopes" do
    map(mode: "test", account_key: "merchant", external_id: "prod_test")
    identity.provider_mappings.create!(provider: "creem", mode: "production", account_key: "merchant", external_id: "cust_live")
    identity.provider_mappings.create!(provider: "creem", mode: "test", account_key: "other", external_id: "cust_other")
    expect(client).to receive(:create_checkout).with(product_id: "prod_test", request_id: "req-1").and_return(
      "id" => "ch_test", "mode" => "test", "status" => "pending", "checkout_url" => "https://checkout.creem.io/ch_test"
    )
    expect(described_class.create(customer_reference: identity.reference, price_key: price.key, adapter: adapter, request_id: "req-1").status).to eq(:pending)
  end

  it "rejects an unknown local billing identity before calling the provider" do
    expect(client).not_to receive(:create_checkout)
    expect { described_class.create(customer_reference: "missing", price_key: "pro-monthly", adapter: adapter) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "rejects providers without hosted checkout support" do
    expect { described_class.create(customer_reference: "account-1", price_key: "pro-monthly", adapter: Chargeable::Providers::Fake.new) }.to raise_error(Chargeable::UnsupportedCapabilityError)
  end

  def start_checkout
    described_class.create(customer_reference: identity.reference, price_key: price.key, adapter: adapter, request_id: "req-1")
  end

  def signed_receipt(event_id: "evt_1", checkout_id: "ch_test", amount: 2900, customer: "cust_test", product_id: "prod_test", status: "paid", using: adapter)
    body = JSON.generate(id: event_id, eventType: "checkout.completed", created_at: 1728734325927, object: {
      id: checkout_id, mode: "test", status: "completed", request_id: "req-1",
      customer: { id: customer }, product: { id: product_id },
      order: { id: "ord_1", customer: customer, product: product_id, amount: amount, currency: "USD", status: status }
    })
    Chargeable::Webhooks.receive(adapter: using, raw_body: body, signature: OpenSSL::HMAC.hexdigest("SHA256", "offline-secret", body))
  end

  it "reserves the attempt before transport and blocks repeat requests after a timeout" do
    map(mode: "test", account_key: "merchant", external_id: "prod_test")
    expect(client).to receive(:create_checkout).once do
      expect(Chargeable::Checkout::Attempt.find_by!(request_id: "req-1").status).to eq(:unresolved)
      raise Chargeable::Creem::Client::TransportError, "timeout"
    end
    expect { start_checkout }.to raise_error(Chargeable::Creem::Client::TransportError)
    expect { start_checkout }.to raise_error(described_class::DuplicateRequestError)
    expect(Chargeable::Checkout::Attempt.count).to eq(1)
  end

  it "recovers an unresolved attempt using a verified completion and is idempotent" do
    map(mode: "test", account_key: "merchant", external_id: "prod_test")
    allow(client).to receive(:create_checkout).and_raise(Chargeable::Creem::Client::TransportError)
    expect { start_checkout }.to raise_error(Chargeable::Creem::Client::TransportError)
    receipt = signed_receipt
    attempt = described_class.correlate(receipt: receipt, adapter: adapter)
    expect(attempt).to have_attributes(status: :correlated, external_checkout_id: "ch_test", completion_receipt_id: receipt.id)
    expect(described_class.correlate(receipt: receipt, adapter: adapter).id).to eq(attempt.id)
    expect(identity.provider_mappings.count).to eq(0)
  end

  it "rejects a conflicting checkout ID, amount, customer, product, or unpaid order" do
    map(mode: "test", account_key: "merchant", external_id: "prod_test")
    identity.provider_mappings.create!(provider: "creem", mode: "test", account_key: "merchant", external_id: "cust_test")
    allow(client).to receive(:create_checkout).and_return("id" => "ch_test", "mode" => "test", "status" => "pending", "checkout_url" => "https://checkout.creem.io/ch_test")
    start_checkout
    [{ checkout_id: "ch_other" }, { amount: 2901 }, { customer: "cust_other" }, { product_id: "prod_other" }, { status: "pending" }].each_with_index do |values, i|
      receipt = signed_receipt(event_id: "evt_#{i}", **values)
      expect { described_class.correlate(receipt: receipt, adapter: adapter) }.to raise_error(described_class::CorrelationError)
    end
    expect(Chargeable::Checkout::Attempt.last.status).to eq(:pending)
  end

  it "rejects calls inside an open transaction before contacting the provider" do
    expect(client).not_to receive(:create_checkout)
    ActiveRecord::Base.transaction do
      expect { start_checkout }.to raise_error(described_class::TransactionOpenError)
    end
    expect(Chargeable::Checkout::Attempt.count).to eq(0)
  end

  it "rejects receipt scope mismatch" do
    other = Chargeable::Creem::Adapter.new(client: client, account_key: "other", webhook_secret: "offline-secret")
    receipt = signed_receipt(using: other)
    expect { described_class.correlate(receipt: receipt, adapter: adapter) }.to raise_error(described_class::CorrelationError)
  end
end
