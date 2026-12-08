require "rails_helper"
require "chargeable-mono"

RSpec.describe "Mono webhook receipt ingestion" do
  around do |example|
    ActiveRecord::Base.transaction(requires_new: true) do
      example.run
      raise ActiveRecord::Rollback
    end
  end

  let(:key) { OpenSSL::PKey::EC.generate("prime256v1") }
  let(:client) { Chargeable::Mono::Client.new(token: "offline-token", mode: :test) }
  let(:adapter) { Chargeable::Mono::Adapter.new(client: client, account_key: "merchant", webhook_public_key: Base64.strict_encode64(key.public_to_pem)) }
  let(:payload) do
    { invoiceId: "invoice_1", status: "success", amount: 4200, finalAmount: 4200,
      ccy: 980, reference: "req_1", modifiedDate: "2026-12-08T12:00:01Z" }
  end

  def receive(raw = JSON.generate(payload), signature: Base64.strict_encode64(key.sign("SHA256", raw)))
    Chargeable::Webhooks.receive(adapter: adapter, raw_body: raw, signature: signature)
  end

  it "persists authenticated revisions once and retains provider time even for late arrivals" do
    first = receive
    expect(first).to have_attributes(provider: "mono", mode: "test", account_key: "merchant", external_object_id: "invoice_1", event_type: "invoice.status")
    expect { expect(receive.id).to eq(first.id) }.not_to change(Chargeable::Webhooks::Receipt, :count)
    older = receive(JSON.generate(payload.merge(status: "processing", modifiedDate: "2026-12-08T12:00:00Z")))
    expect(older.occurred_at).to be < first.occurred_at
    expect(Chargeable::Webhooks::Receipt.where(provider: "mono").count).to eq(2)
  end

  it "rejects conflicting bodies for a single revision" do
    receive
    expect { receive(JSON.generate(payload.merge(status: "failure"))) }.to raise_error(Chargeable::Webhooks::ConflictingEventError)
    expect(Chargeable::Webhooks::Receipt.where(provider: "mono").count).to eq(1)
  end

  it "does not persist invalid signatures or grant payment capabilities" do
    expect { receive(signature: "invalid") }.to raise_error(Chargeable::Mono::WebhookVerifier::InvalidSignature)
    expect(Chargeable::Webhooks::Receipt.where(provider: "mono").count).to eq(0)
    expect(adapter.supports?(:checkout_correlation)).to be(false)
    expect(adapter.supports?(:subscription_lifecycle)).to be(false)
  end
end
