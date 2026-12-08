require "spec_helper"

RSpec.describe Chargeable::Creem::WebhookVerifier do
  let(:secret) { "offline-secret" }
  let(:verifier) { described_class.new(secret: secret, mode: :test) }
  let(:envelope) do
    { "id" => "evt_1", "eventType" => "checkout.completed", "created_at" => 1728734325927,
      "object" => { "id" => "ch_1", "mode" => "test", "request_id" => "req_1", "status" => "completed",
                    "customer" => { "id" => "cust_1", "email" => "private@example.test", "name" => "Private" },
                    "product" => { "id" => "prod_1" }, "metadata" => { "secret" => "private" },
                    "order" => { "id" => "ord_1", "amount" => 1000, "currency" => "EUR", "status" => "paid" } } }
  end
  let(:body) { JSON.generate(envelope) }

  def sign(value)
    OpenSSL::HMAC.hexdigest("SHA256", secret, value)
  end

  it "authenticates the original bytes and normalizes only allowlisted fields" do
    event = verifier.verify(raw_body: body, signature: sign(body))
    expect(event.id).to eq("evt_1")
    expect(event.type).to eq("checkout.completed")
    expect(event.external_object_id).to eq("ch_1")
    expect(event.occurred_at.to_i).to eq(1728734325)
    expect(event.data).to include("customer_id" => "cust_1", "product_id" => "prod_1", "request_id" => "req_1")
    expect(event.data.fetch("order")).to include("amount" => 1000, "currency" => "EUR")
    expect(event.data.to_json).not_to include("private", "metadata", "email")
    expect(verifier.inspect).not_to include(secret)
  end

  it "rejects altered raw bytes even if the parsed JSON is identical" do
    expect { verifier.verify(raw_body: body + " ", signature: sign(body)) }.to raise_error(described_class::InvalidSignature)
  end

  it "rejects malformed or absent signatures and oversized bodies" do
    [nil, "", "not-hex", "a" * 63, "a" * 66].each do |signature|
      expect { verifier.verify(raw_body: body, signature: signature) }.to raise_error(described_class::InvalidSignature)
    end
    oversized = "x" * (described_class::MAX_BODY_BYTES + 1)
    expect { verifier.verify(raw_body: oversized, signature: sign(oversized)) }.to raise_error(described_class::InvalidSignature)
  end

  it "rejects signed malformed JSON and invalid envelopes" do
    ["{", "[]", '{"id":"evt"}'].each do |invalid|
      expect { verifier.verify(raw_body: invalid, signature: sign(invalid)) }.to raise_error(described_class::InvalidEvent)
    end
  end

  it "rejects an explicit mismatching mode" do
    envelope["object"]["mode"] = "production"
    expect { verifier.verify(raw_body: body, signature: sign(body)) }.to raise_error(described_class::InvalidEvent)
  end

  it "normalizes expanded subscription relations without storing nested PII" do
    envelope["object"]["subscription"] = { "id" => "sub_1", "mode" => "test", "status" => "active",
      "customer" => { "id" => "cust_1", "email" => "private@example.test" }, "product" => { "id" => "prod_1" } }
    event = verifier.verify(raw_body: body, signature: sign(body))
    expect(event.data.fetch("subscription")).to eq("id" => "sub_1", "status" => "active", "customer" => "cust_1", "product" => "prod_1")
    expect(event.data.to_json).not_to include("private@example.test")
  end

  it "accepts prod only for the production scope" do
    envelope["object"]["mode"] = "prod"
    production = described_class.new(secret: secret, mode: :production)
    expect(production.verify(raw_body: body, signature: sign(body)).id).to eq("evt_1")
    expect { verifier.verify(raw_body: body, signature: sign(body)) }.to raise_error(described_class::InvalidEvent)
  end

  it "accepts events omitting mode using the trusted endpoint scope" do
    envelope["object"].delete("mode")
    expect(verifier.verify(raw_body: body, signature: sign(body)).id).to eq("evt_1")
  end
end
