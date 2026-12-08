require "spec_helper"
require "digest"
require "chargeable-mono"
require_relative "../../../spec/contracts/shared/provider"

RSpec.describe Chargeable::Mono::Adapter do
  let(:client) { instance_double(Chargeable::Mono::Client, mode: :test) }
  subject { described_class.new(client: client, account_key: "merchant") }
  let(:amount_arguments) { { customer_reference: "account", price_reference: "one-time", amount_minor: 4200, currency: "UAH", request_id: "req_1" } }
  let(:expected_checkout_id) { "invoice_1" }
  let(:expected_checkout_url) { "https://pay.mbnk.biz/invoice_1" }
  let(:response) { { "invoiceId" => expected_checkout_id, "pageUrl" => expected_checkout_url } }

  before do
    allow(client).to receive(:create_invoice).with(amount_minor: 4200, currency: "UAH", reference: "req_1").and_return(response)
  end

  it_behaves_like "a provider", [:amount_hosted_checkout, :amount_recurring_checkout, :subscription_schedule_read, :subscription_schedule_cancel, :payment_confirmation]
  it_behaves_like "an amount-based hosted checkout provider"

  context "with a configured webhook public key" do
    let(:key) { OpenSSL::PKey::EC.generate("prime256v1") }
    subject { described_class.new(client: client, account_key: "merchant", webhook_public_key: Base64.strict_encode64(key.public_to_pem)) }
    let(:signed_body) { JSON.generate(invoiceId: "invoice_1", status: "success", amount: 4200, ccy: 980, reference: "req_1", modifiedDate: "2026-12-08T12:00:01Z") }
    let(:valid_signature) { Base64.strict_encode64(key.sign("SHA256", signed_body)) }
    let(:invalid_signature) { "invalid" }
    let(:signature_error) { Chargeable::Mono::WebhookVerifier::InvalidSignature }
    let(:expected_event_id) { "invoice_#{Digest::SHA256.hexdigest(JSON.generate(["invoice_1", "2026-12-08T12:00:01.000Z"]))}" }
    let(:expected_event_type) { "invoice.status" }
    let(:expected_object_id) { "invoice_1" }

    it_behaves_like "a provider", [:amount_hosted_checkout, :amount_recurring_checkout, :subscription_schedule_read, :subscription_schedule_cancel, :webhook_verification, :payment_confirmation]
    it_behaves_like "a webhook verification provider"
  end

  context "with an authenticated payment snapshot" do
    let(:data) { { "invoiceId" => "invoice_1", "reference" => "req_1", "status" => "success",
      "amount" => 4200, "finalAmount" => 4200, "ccy" => 980, "modifiedDate" => "2026-12-08T12:00:01Z" } }
    let(:expected_payment_snapshot) do
      Chargeable::Payments::Snapshot.new(external_checkout_id: "invoice_1", request_id: "req_1",
        amount_minor: 4200, currency: "UAH", provider_status: "success", status: :paid,
        final_amount_minor: 4200, observed_at: Time.iso8601(data.fetch("modifiedDate")))
    end
    let(:payment_receipt) do
      Struct.new(:event_type, :external_object_id, :occurred_at, :data).new("invoice.status",
        "invoice_1", expected_payment_snapshot.observed_at, data)
    end
    before { allow(client).to receive(:invoice_status).with(invoice_id: "invoice_1").and_return(data) }

    it_behaves_like "a payment confirmation provider"
  end

  it "creates a recurring checkout without sending an invented external product or merchant reference" do
    expect(client).to receive(:create_subscription).with(amount_minor: 4200, currency: "UAH", billing_interval: "month", interval_count: 1)
      .and_return("subscriptionId" => "s2_test", "pageUrl" => "https://pay.mbnk.biz/s2_test")
    session = subject.create_recurring_checkout(**amount_arguments, billing_interval: "month", interval_count: 1)
    expect(session).to have_attributes(id: "s2_test", status: :pending, request_id: "req_1", provider: :mono)
  end

  it "normalizes schedule data without exposing wallet tokens or claiming paid access" do
    allow(client).to receive(:subscription_status).with(subscription_id: "s2_test").and_return(
      "subscriptionId" => "s2_test", "status" => "active", "amount" => 4200, "ccy" => 980, "interval" => "1m",
      "nextChargeDate" => "2027-01-08T12:00:00Z", "summary" => { "totalPaid" => 1, "totalFailed" => 0 },
      "walletData" => { "cardToken" => "private" })
    schedule = subject.subscription_schedule(external_checkout_id: "s2_test")
    expect(schedule).to have_attributes(provider_status: "active", billing_interval: "month", interval_count: 1, total_paid: 1)
    expect(schedule.to_h.keys).not_to include(:walletData, :cardToken, :current_period_end)
    expect(subject.supports?(:subscription_lifecycle)).to be(false)
  end

  context "with experimental charge history" do
    subject { described_class.new(client: client, account_key: "merchant", experimental_charge_history: true) }
    it_behaves_like "a provider", [:amount_hosted_checkout, :amount_recurring_checkout, :subscription_schedule_read,
      :subscription_schedule_cancel, :subscription_charge_history, :payment_confirmation]
  end

  it "registers the Mono provider explicitly" do
    expect(Chargeable.providers.fetch(:mono)).to eq(described_class)
    expect(subject.provider_key).to eq(:mono)
  end

  it "rejects missing or unsafe provider redirects" do
    [nil, "http://pay.mbnk.biz/invoice_1", "https://pay.mbnk.biz.attacker.example/invoice_1",
     "https://user@pay.mbnk.biz/invoice_1", "https://pay.mbnk.biz:444/invoice_1", "https://pay.mbnk.biz/"].each do |url|
      allow(client).to receive(:create_invoice).and_return(response.merge("pageUrl" => url))
      expect { subject.create_amount_checkout(**amount_arguments) }.to raise_error(Chargeable::Mono::Client::InvalidResponseError)
    end
  end

  it "rejects a missing invoice ID" do
    allow(client).to receive(:create_invoice).and_return(response.merge("invoiceId" => nil))
    expect { subject.create_amount_checkout(**amount_arguments) }.to raise_error(Chargeable::Mono::Client::InvalidResponseError)
  end
end
