require "spec_helper"
require "uri"
require "digest"
require_relative "shared/provider"

RSpec.describe Chargeable::Provider do
  it_behaves_like "a provider", []
end

RSpec.describe Chargeable::Providers::Fake do
  it_behaves_like "a provider", [:checkout]
  it_behaves_like "a simulated checkout provider"
end

RSpec.describe Chargeable::Creem::Adapter do
  let(:client) { instance_double(Chargeable::Creem::Client, mode: :test) }
  let(:secret) { "offline-secret" }
  subject { described_class.new(client: client, account_key: "merchant") }

  it "registers the provider class" do
    expect(Chargeable.providers.fetch(:creem)).to eq(described_class)
  end

  it_behaves_like "a provider", [:hosted_checkout]

  context "with a hosted checkout transport fixture" do
    let(:hosted_arguments) do
      { customer_reference: "account", price_reference: "monthly", external_kind: "product", external_id: "prod_1", request_id: "req_1" }
    end
    let(:expected_checkout_id) { "ch_1" }
    let(:expected_checkout_url) { "https://checkout.creem.io/ch_1" }

    before do
      allow(client).to receive(:create_checkout).with(product_id: "prod_1", request_id: "req_1").and_return(
        "id" => expected_checkout_id, "mode" => "test", "status" => "pending", "checkout_url" => expected_checkout_url
      )
    end

    it_behaves_like "a hosted checkout provider"
  end

  context "with webhook credentials" do
    subject { described_class.new(client: client, account_key: "merchant", webhook_secret: secret) }

    it_behaves_like "a provider", [:hosted_checkout, :webhook_verification, :checkout_correlation, :subscription_lifecycle]

    let(:expected_event_id) { "evt_1" }
    let(:expected_event_type) { "checkout.completed" }
    let(:expected_object_id) { "ch_1" }
    let(:signed_body) do
      JSON.generate(id: expected_event_id, eventType: expected_event_type, created_at: 1728734325927, object: {
        id: expected_object_id, mode: "test", status: "completed", request_id: "req_1",
        customer: { id: "cust_1" }, product: { id: "prod_1" },
        order: { id: "ord_1", customer: "cust_1", product: "prod_1", amount: 1000, currency: "EUR", status: "paid", type: "recurring" },
        subscription: { id: "sub_1", customer: "cust_1", product: "prod_1", status: "active" }
      })
    end
    let(:valid_signature) { OpenSSL::HMAC.hexdigest("SHA256", secret, signed_body) }
    let(:invalid_signature) { "a" * 64 }
    let(:signature_error) { Chargeable::Creem::WebhookVerifier::InvalidSignature }

    def receipt_from(body)
      event = subject.verify_webhook(raw_body: body, signature: OpenSSL::HMAC.hexdigest("SHA256", secret, body))
      Struct.new(:event_type, :external_object_id, :data).new(event.type, event.external_object_id, event.data)
    end

    let(:recurring_receipt) { receipt_from(signed_body) }
    let(:paid_receipt) do
      receipt_from(JSON.generate(id: "evt_paid", eventType: "subscription.paid", created_at: 1728734327355, object: {
        id: "sub_1", status: "active", customer: { id: "cust_1" }, product: { id: "prod_1" },
        last_transaction_id: "tran_1", current_period_start_date: "2024-10-12T11:58:38Z", current_period_end_date: "2024-11-12T11:58:38Z"
      }))
    end
    let(:canceled_receipt) do
      receipt_from(JSON.generate(id: "evt_cancel", eventType: "subscription.canceled", created_at: 1728734337932, object: {
        id: "sub_1", status: "canceled", customer: { id: "cust_1" }, product: { id: "prod_1" }, canceled_at: "2024-10-12T11:58:57Z"
      }))
    end
    let(:expected_origin) { Chargeable::Subscriptions::Origin.new(subscription_id: "sub_1", customer_id: "cust_1", product_id: "prod_1") }
    let(:expected_paid_change) do
      Chargeable::Subscriptions::Change.new(subscription_id: "sub_1", customer_id: "cust_1", product_id: "prod_1", kind: :paid,
        period_start: Time.iso8601("2024-10-12T11:58:38Z"), period_end: Time.iso8601("2024-11-12T11:58:38Z"), transaction_id: "tran_1", canceled_at: nil)
    end
    let(:expected_canceled_change) do
      Chargeable::Subscriptions::Change.new(subscription_id: "sub_1", customer_id: "cust_1", product_id: "prod_1", kind: :canceled,
        period_start: nil, period_end: nil, transaction_id: nil, canceled_at: Time.iso8601("2024-10-12T11:58:57Z"))
    end

    it_behaves_like "a webhook verification provider"
    it_behaves_like "a subscription lifecycle provider"

    it "normalizes the verified checkout completion" do
      expect(subject.checkout_completion(receipt: recurring_receipt)).to eq(
        Chargeable::Checkout::Completion.new(request_id: "req_1", checkout_id: "ch_1", external_kind: "product", external_id: "prod_1", customer_id: "cust_1", amount_minor: 1000, currency: "EUR")
      )
    end
  end
end
