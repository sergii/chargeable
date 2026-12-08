require "spec_helper"
require "chargeable-mono"

RSpec.describe Chargeable::Mono::WebhookVerifier do
  let(:private_key) { OpenSSL::PKey::EC.generate("prime256v1") }
  let(:public_key) { Base64.strict_encode64(private_key.public_to_pem) }
  let(:payload) do
    {
      "invoiceId" => "invoice_1", "status" => "success", "amount" => 4200, "ccy" => 980,
      "finalAmount" => 4200, "reference" => "req_1", "createdDate" => "2026-12-08T12:00:00Z",
      "modifiedDate" => "2026-12-08T12:00:01.123Z",
      "paymentInfo" => { "maskedPan" => "private-card", "tranId" => "private-transaction" },
      "cancelList" => [{ "rrn" => "private-rrn" }]
    }
  end
  let(:body) { JSON.generate(payload) }
  subject(:verifier) { described_class.new(public_key: public_key) }

  def sign(raw)
    Base64.strict_encode64(private_key.sign("SHA256", raw))
  end

  it "authenticates original bytes and normalizes only allowlisted data" do
    event = verifier.verify(raw_body: body, signature: sign(body))
    expect(event).to have_attributes(type: "invoice.status", external_object_id: "invoice_1",
      occurred_at: Time.iso8601("2026-12-08T12:00:01.123Z"), digest: Digest::SHA256.hexdigest(body))
    expect(event.id).to match(/\Ainvoice_[a-f0-9]{64}\z/)
    expect(event.data).to eq("status" => "success", "amount" => 4200, "ccy" => 980,
      "finalAmount" => 4200, "reference" => "req_1", "cancellation_present" => true)
  end

  it "identifies the invoice revision independent of signature randomness and equivalent timestamps" do
    first = verifier.verify(raw_body: body, signature: sign(body))
    expect(verifier.verify(raw_body: body, signature: sign(body)).id).to eq(first.id)
    other = JSON.generate(payload.merge("modifiedDate" => "2026-12-08T14:00:01.123+02:00"))
    expect(verifier.verify(raw_body: other, signature: sign(other)).id).to eq(first.id)
    later = JSON.generate(payload.merge("modifiedDate" => "2026-12-08T12:00:02Z"))
    expect(verifier.verify(raw_body: later, signature: sign(later)).id).not_to eq(first.id)
  end

  it "rejects changed bytes, wrong public keys, malformed signatures and oversized bodies" do
    expect { verifier.verify(raw_body: body + " ", signature: sign(body)) }.to raise_error(described_class::InvalidSignature)
    other_key = OpenSSL::PKey::EC.generate("prime256v1")
    expect { verifier.verify(raw_body: body, signature: Base64.strict_encode64(other_key.sign("SHA256", body))) }.to raise_error(described_class::InvalidSignature)
    [nil, "", "not-base64!", Base64.strict_encode64("invalid DER"), "a" * 129].each do |signature|
      expect { verifier.verify(raw_body: body, signature: signature) }.to raise_error(described_class::InvalidSignature)
    end
    expect { verifier.verify(raw_body: "x" * (described_class::MAX_BODY_BYTES + 1), signature: sign(body)) }.to raise_error(described_class::InvalidSignature)
  end

  it "rejects invalid signed payloads" do
    invalid = ["not-json", "[]"] + [
      { "invoiceId" => nil }, { "status" => [] }, { "amount" => -1 }, { "amount" => 4.2 },
      { "ccy" => "980" }, { "finalAmount" => -1 }, { "reference" => [] },
      { "modifiedDate" => "2026-12-08" }, { "modifiedDate" => "2026-12-08T12:00:01.1234Z" },
      { "modifiedDate" => "2026-12-07T12:00:00Z" }
    ].map { |fields| JSON.generate(payload.merge(fields)) }
    invalid.each do |raw|
      expect { verifier.verify(raw_body: raw, signature: sign(raw)) }.to raise_error(described_class::InvalidEvent)
    end
  end

  it "rejects malformed or private key configuration and unsupported algorithms" do
    rsa = OpenSSL::PKey::RSA.generate(2048)
    [nil, "invalid", Base64.strict_encode64(private_key.private_to_pem),
     Base64.strict_encode64(rsa.public_to_pem)].each do |key|
      expect { described_class.new(public_key: key) }.to raise_error(ArgumentError, "Invalid Mono public key")
    end
  end
end
