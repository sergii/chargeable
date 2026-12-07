require "rails_helper"

RSpec.describe Chargeable::Webhooks do
  around do |example|
    ActiveRecord::Base.transaction(requires_new: true) do
      example.run
      raise ActiveRecord::Rollback
    end
  end

  let(:secret) { "offline-secret" }
  let(:client) { Chargeable::Creem::Client.new(api_key: "offline-test") }
  let(:adapter) { Chargeable::Creem::Adapter.new(client: client, account_key: "merchant", webhook_secret: secret) }
  let(:body) { JSON.generate(id: "evt_1", eventType: "checkout.completed", created_at: 1728734325927, object: { id: "ch_1", mode: "test" }) }

  def receive(raw = body, using: adapter)
    described_class.receive(adapter: using, raw_body: raw, signature: OpenSSL::HMAC.hexdigest("SHA256", secret, raw))
  end

  it "persists a verified event exactly once on redelivery" do
    expect { receive }.to change(Chargeable::Webhooks::Receipt, :count).by(1)
    first = receive
    expect { expect(receive.id).to eq(first.id) }.not_to change(Chargeable::Webhooks::Receipt, :count)
    expect(first.reload).to have_attributes(provider: "creem", mode: "test", account_key: "merchant", external_id: "evt_1", event_type: "checkout.completed")
  end

  it "rejects conflicting signed content for the same event ID" do
    receive
    expect { receive(body + " ") }.to raise_error(described_class::ConflictingEventError)
    expect(Chargeable::Webhooks::Receipt.count).to eq(1)
  end

  it "does not persist unauthenticated events" do
    expect {
      expect { described_class.receive(adapter: adapter, raw_body: body, signature: "a" * 64) }.to raise_error(Chargeable::Creem::WebhookVerifier::InvalidSignature)
    }.not_to change(Chargeable::Webhooks::Receipt, :count)
  end

  it "isolates event IDs by configured merchant scope" do
    other = Chargeable::Creem::Adapter.new(client: client, account_key: "other", webhook_secret: secret)
    receive
    expect { receive(using: other) }.to change(Chargeable::Webhooks::Receipt, :count).by(1)
  end

  it "rejects adapters without configured webhook verification" do
    unconfigured = Chargeable::Creem::Adapter.new(client: client, account_key: "merchant")
    expect { receive(using: unconfigured) }.to raise_error(Chargeable::UnsupportedCapabilityError)
  end
end
