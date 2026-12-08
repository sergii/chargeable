require "rails_helper"
require "chargeable-mono"

RSpec.describe "Amount-based hosted checkout" do
  let!(:identity) { Chargeable::Customers::Identity.create!(reference: "account") }
  let(:product) { Chargeable::Catalog::Product.create!(key: "one-time", name: "One-time") }
  let(:price) { product.prices.create!(key: "once", amount_minor: 4200, currency: "UAH") }
  let(:client) { instance_double(Chargeable::Mono::Client, mode: :test) }
  let(:adapter) { Chargeable::Mono::Adapter.new(client: client, account_key: "merchant") }

  after do
    Chargeable::Checkout::Attempt.delete_all
    Chargeable::Customers::ProviderMapping.delete_all
    Chargeable::Customers::Identity.delete_all
    Chargeable::Catalog::ProviderMapping.delete_all
    Chargeable::Catalog::Price.delete_all
    Chargeable::Catalog::Product.delete_all
  end

  def checkout
    Chargeable::Checkout.create(customer_reference: identity.reference, price_key: price.key, adapter: adapter, request_id: "req_1")
  end

  it "reserves the local amount without artificial external product or customer mappings" do
    expect(client).to receive(:create_invoice).with(amount_minor: 4200, currency: "UAH", reference: "req_1") do
      expect(Chargeable::Checkout::Attempt.find_by!(request_id: "req_1")).to have_attributes(
        status: :unresolved, external_kind: nil, external_id: nil, amount_minor: 4200, currency: "UAH")
      { "invoiceId" => "invoice_1", "pageUrl" => "https://pay.mbnk.biz/invoice_1" }
    end
    expect(checkout).to have_attributes(id: "invoice_1", status: :pending, provider: :mono)
    expect(Chargeable::Checkout::Attempt.last).to have_attributes(external_checkout_id: "invoice_1", status: :pending)
    expect(price.provider_mappings.count).to eq(0)
  end

  it "does not create a second remote invoice after an ambiguous failure" do
    expect(client).to receive(:create_invoice).once.and_raise(Chargeable::Mono::Client::TransportError)
    expect { checkout }.to raise_error(Chargeable::Mono::Client::TransportError)
    expect { checkout }.to raise_error(Chargeable::Checkout::DuplicateRequestError)
    expect(Chargeable::Checkout::Attempt.last.status).to eq(:unresolved)
  end

  it "reserves recurring checkout before provider creation and reads its verified schedule" do
    price.update!(billing_interval: "month", interval_count: 1)
    expect(client).not_to receive(:create_invoice)
    expect(client).to receive(:create_subscription).with(amount_minor: 4200, currency: "UAH", billing_interval: "month", interval_count: 1) do
      expect(Chargeable::Checkout::Attempt.find_by!(request_id: "req_1")).to have_attributes(status: :unresolved, billing_interval: "month", interval_count: 1)
      { "subscriptionId" => "s2_test", "pageUrl" => "https://pay.mbnk.biz/s2_test" }
    end
    expect(checkout).to have_attributes(id: "s2_test", status: :pending)
    attempt = Chargeable::Checkout::Attempt.last
    schedule = { "subscriptionId" => "s2_test", "status" => "active", "amount" => 4200, "ccy" => 980, "interval" => "1m" }
    allow(client).to receive(:subscription_status).with(subscription_id: "s2_test").and_return(schedule)
    expect(Chargeable::Subscriptions.read_schedule(attempt: attempt, adapter: adapter)).to have_attributes(provider_status: "active")
    expect(Chargeable::Subscriptions::Subscription.count).to eq(0)
    expect(Chargeable::Payments::Payment.count).to eq(0)
    allow(client).to receive(:subscription_status).and_return(schedule.merge("amount" => 4300))
    expect { Chargeable::Subscriptions.read_schedule(attempt: attempt, adapter: adapter) }.to raise_error(Chargeable::Subscriptions::LifecycleError)
    expect { checkout }.to raise_error(Chargeable::Checkout::DuplicateRequestError)
  end

  it "leaves a recurring attempt unresolved after an ambiguous transport failure" do
    price.update!(billing_interval: "week", interval_count: 2)
    expect(client).to receive(:create_subscription).once.and_raise(Chargeable::Mono::Client::TransportError)
    expect { checkout }.to raise_error(Chargeable::Mono::Client::TransportError)
    expect { checkout }.to raise_error(Chargeable::Checkout::DuplicateRequestError)
    expect(Chargeable::Checkout::Attempt.last.status).to eq(:unresolved)
  end
end
