require "rails_helper"

RSpec.describe Chargeable::Checkout do
  around do |example|
    ActiveRecord::Base.transaction(requires_new: true) do
      example.run
      raise ActiveRecord::Rollback
    end
  end

  let!(:identity) { Chargeable::Customers::Identity.create!(reference: "account-1") }
  let(:client) { instance_double(Chargeable::Creem::Client, mode: :test) }
  let(:adapter) { Chargeable::Creem::Adapter.new(client: client, account_key: "merchant") }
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
end
