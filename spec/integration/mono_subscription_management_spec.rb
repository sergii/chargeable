require "rails_helper"
require "chargeable-mono"

RSpec.describe "Mono subscription management" do
  let!(:identity) { Chargeable::Customers::Identity.create!(reference: "account") }
  let!(:product) { Chargeable::Catalog::Product.create!(key: "pro", name: "Pro") }
  let!(:price) { product.prices.create!(key: "monthly", currency: "UAH", amount_minor: 4200, billing_interval: "month", interval_count: 1) }
  let(:client) { instance_double(Chargeable::Mono::Client, mode: :test) }
  let(:adapter) { Chargeable::Mono::Adapter.new(client: client, account_key: "merchant", experimental_charge_history: true) }
  let(:from) { Time.utc(2026, 12, 1) }
  let(:to) { Time.utc(2026, 12, 31) }
  let(:schedule) { { "subscriptionId" => "s2_test", "status" => "active", "amount" => 4200, "ccy" => 980, "interval" => "1m" } }
  let(:history) do
    { "payments" => [{ "amount" => 4200, "ccy" => 980, "status" => "success", "chargedAt" => "2026-12-08T12:00:00Z", "walletData" => { "cardToken" => "private" } }],
      "pagination" => { "currentPage" => 1, "totalPages" => 1, "totalItems" => 1, "itemsPerPage" => 20 } }
  end
  let!(:attempt) do
    allow(client).to receive(:create_subscription).and_return("subscriptionId" => "s2_test", "pageUrl" => "https://pay.mbnk.biz/s2_test")
    Chargeable::Checkout.create(customer_reference: identity.reference, price_key: price.key, adapter: adapter, request_id: "req_1")
    Chargeable::Checkout::Attempt.find_by!(request_id: "req_1")
  end

  before { allow(client).to receive(:subscription_status).with(subscription_id: "s2_test").and_return(schedule) }

  after do
    Chargeable::Subscriptions::Cancellation.delete_all
    Chargeable::Checkout::Attempt.delete_all
    Chargeable::Customers::Identity.delete_all
    Chargeable::Catalog::Price.delete_all
    Chargeable::Catalog::Product.delete_all
  end

  def read_charges(using: adapter)
    Chargeable::Subscriptions.read_charges(attempt: attempt, adapter: using, date_from: from, date_to: to)
  end

  it "normalizes an opt-in history page without granting paid access or storing wallet data" do
    expect(client).to receive(:subscription_payments).with(subscription_id: "s2_test", date_from: from, date_to: to, page: 1, limit: 20).and_return(history)
    page = read_charges
    expect(page).to have_attributes(current_page: 1, total_items: 1, total_pages: 1)
    expect(page.observations.first.to_h).to eq(charged_at: Time.utc(2026, 12, 8, 12), amount_minor: 4200, currency: "UAH", provider_status: "success")
    expect(Chargeable::Subscriptions::Subscription.count).to eq(0)
    expect(Chargeable::Payments::Payment.count).to eq(0)
  end

  it "requires explicit opt-in before reading experimental history" do
    standard = Chargeable::Mono::Adapter.new(client: client, account_key: "merchant")
    expect(client).not_to receive(:subscription_payments)
    expect { read_charges(using: standard) }.to raise_error(Chargeable::UnsupportedCapabilityError)
  end

  it "rejects malformed pages, ambiguous timestamps and mismatched amounts" do
    [history.merge("payments" => nil),
     history.merge("payments" => [history["payments"].first.merge("amount" => 4300)]),
     history.merge("payments" => history["payments"] * 2, "pagination" => history["pagination"].merge("totalItems" => 2))].each do |payload|
      allow(client).to receive(:subscription_payments).and_return(payload)
      expect { read_charges }.to raise_error(Chargeable::Subscriptions::LifecycleError)
    end
  end

  it "reserves a cancellation, sends it once, and confirms only from a subsequent read" do
    expect(client).to receive(:cancel_subscription).once.with(subscription_id: "s2_test") do
      expect(Chargeable::Subscriptions::Cancellation.find_by!(attempt: attempt).status).to eq("unresolved")
      true
    end
    command = Chargeable::Subscriptions.cancel_schedule(attempt: attempt, adapter: adapter)
    expect(command.status).to eq("acknowledged")
    expect(Chargeable::Subscriptions.cancel_schedule(attempt: attempt, adapter: adapter).id).to eq(command.id)
    allow(client).to receive(:subscription_status).and_return(schedule.merge("status" => "cancelled"))
    expect(Chargeable::Subscriptions.confirm_cancellation(attempt: attempt, adapter: adapter).status).to eq("confirmed")
  end

  it "does not repeat cancellation after a timeout; confirms via polling only" do
    expect(client).to receive(:cancel_subscription).once.and_raise(Chargeable::Mono::Client::TransportError)
    expect { Chargeable::Subscriptions.cancel_schedule(attempt: attempt, adapter: adapter) }.to raise_error(Chargeable::Mono::Client::TransportError)
    expect(Chargeable::Subscriptions.cancel_schedule(attempt: attempt, adapter: adapter).status).to eq("unresolved")
    allow(client).to receive(:subscription_status).and_return(schedule.merge("status" => "cancelled"))
    expect(Chargeable::Subscriptions.confirm_cancellation(attempt: attempt, adapter: adapter).status).to eq("confirmed")
  end

  it "does not send cancellation if already cancelled or scope is wrong" do
    expect(client).not_to receive(:cancel_subscription)
    other = Chargeable::Mono::Adapter.new(client: client, account_key: "other")
    expect { Chargeable::Subscriptions.cancel_schedule(attempt: attempt, adapter: other) }.to raise_error(Chargeable::Subscriptions::LifecycleError)
    allow(client).to receive(:subscription_status).and_return(schedule.merge("status" => "cancelled"))
    expect(Chargeable::Subscriptions.cancel_schedule(attempt: attempt, adapter: adapter).status).to eq("confirmed")
  end

  it "refuses cancellation within a transaction" do
    expect(client).not_to receive(:cancel_subscription)
    ActiveRecord::Base.transaction do
      expect { Chargeable::Subscriptions.cancel_schedule(attempt: attempt, adapter: adapter) }.to raise_error(Chargeable::Subscriptions::LifecycleError)
    end
  end
end
