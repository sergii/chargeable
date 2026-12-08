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

  it_behaves_like "a provider", [:amount_hosted_checkout, :payment_confirmation]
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

    it_behaves_like "a provider", [:amount_hosted_checkout, :webhook_verification, :payment_confirmation]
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
