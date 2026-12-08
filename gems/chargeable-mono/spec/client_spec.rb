require "spec_helper"
require "chargeable-mono"

RSpec.describe Chargeable::Mono::Client do
  let(:factory) { double("HTTP factory") }
  let(:http) { double("HTTP connection").as_null_object }
  let(:response) { instance_double(Net::HTTPResponse, code: "200", body: '{"invoiceId":"invoice_1","pageUrl":"https://pay.mbnk.biz/invoice_1"}') }
  subject(:client) { described_class.new(token: "offline-token", mode: :test, http_factory: factory) }

  before do
    allow(factory).to receive(:new).with("api.monobank.ua", 443).and_return(http)
    allow(http).to receive(:start).and_yield(http)
    allow(http).to receive(:request).and_return(response)
  end

  it "sends documented invoice fields and verifies TLS with no retries" do
    expect(http).to receive(:use_ssl=).with(true)
    expect(http).to receive(:verify_mode=).with(OpenSSL::SSL::VERIFY_PEER)
    expect(http).to receive(:max_retries=).with(0)
    expect(http).to receive(:request) do |request|
      expect(request).to be_a(Net::HTTP::Post)
      expect(request.path).to eq("/api/merchant/invoice/create")
      expect(request["X-Token"]).to eq("offline-token")
      expect(JSON.parse(request.body)).to eq("amount" => 4200, "ccy" => 980,
        "merchantPaymInfo" => { "reference" => "req_1" }, "paymentType" => "debit")
      response
    end
    expect(client.create_invoice(amount_minor: 4200, currency: "UAH", reference: "req_1").fetch("invoiceId")).to eq("invoice_1")
  end

  it "creates recurring subscriptions with documented interval syntax" do
    expect(http).to receive(:request) do |request|
      expect(request.path).to eq("/api/merchant/subscription/create")
      expect(request["X-Token"]).to eq("offline-token")
      expect(JSON.parse(request.body)).to eq("amount" => 4200, "ccy" => 980, "interval" => "2w")
      response
    end
    client.create_subscription(amount_minor: 4200, currency: "UAH", billing_interval: "week", interval_count: 2)
  end

  it "reads a subscription schedule using its provider ID" do
    expect(http).to receive(:request) do |request|
      expect(request).to be_a(Net::HTTP::Get)
      expect(request.path).to eq("/api/merchant/subscription/status?subscriptionId=s2_test")
      response
    end
    client.subscription_status(subscription_id: "s2_test")
  end

  it "rejects invalid recurring inputs before network I/O" do
    expect(factory).not_to receive(:new)
    expect { client.create_subscription(amount_minor: 4200, currency: "UAH", billing_interval: "hour", interval_count: 1) }.to raise_error(ArgumentError)
    expect { client.create_subscription(amount_minor: 4200, currency: "UAH", billing_interval: "month", interval_count: 0) }.to raise_error(ArgumentError)
  end

  it "reads subscription charge history with RFC3339 dates and pagination" do
    allow(response).to receive(:body).and_return('{"payments":[],"pagination":{}}')
    expect(http).to receive(:request) do |request|
      uri = URI.parse(request.path)
      expect(uri.path).to eq("/api/merchant/subscription/payments")
      expect(URI.decode_www_form(uri.query).to_h).to eq(
        "subscriptionId" => "s2_test", "dateFrom" => "2026-12-01T00:00:00.000Z",
        "dateTo" => "2026-12-31T00:00:00.000Z", "page" => "2", "limit" => "10")
      expect(request["X-Token"]).to eq("offline-token")
      response
    end
    client.subscription_payments(subscription_id: "s2_test", date_from: Time.utc(2026, 12, 1), date_to: Time.utc(2026, 12, 31), page: 2, limit: 10)
  end

  it "rejects invalid history filters before transport" do
    expect(factory).not_to receive(:new)
    expect { client.subscription_payments(subscription_id: "s2_test", date_from: nil) }.to raise_error(ArgumentError)
    expect { client.subscription_payments(subscription_id: "s2_test", date_from: Time.utc(2026, 12, 2), date_to: Time.utc(2026, 12, 1)) }.to raise_error(ArgumentError)
    expect { client.subscription_payments(subscription_id: "s2_test", date_from: Time.utc(2026, 12, 1), limit: 101) }.to raise_error(ArgumentError)
  end

  it "sends cancellation without refundAmount and accepts the documented empty response" do
    allow(response).to receive(:body).and_return("")
    expect(http).to receive(:max_retries=).with(0)
    expect(http).to receive(:request).once do |request|
      expect(request).to be_a(Net::HTTP::Post)
      expect(request.path).to eq("/api/merchant/subscription/edit")
      expect(JSON.parse(request.body)).to eq("subscriptionId" => "s2_test", "action" => "cancel")
      response
    end
    expect(client.cancel_subscription(subscription_id: "s2_test")).to be(true)
  end

  it "rejects an unexpected cancellation response or ambiguous transport" do
    expect { client.cancel_subscription(subscription_id: "s2_test") }.to raise_error(described_class::InvalidResponseError)
    expect(http).to receive(:request).once.and_raise(Net::ReadTimeout)
    expect { client.cancel_subscription(subscription_id: "s2_test") }.to raise_error(described_class::TransportError)
  end

  it "reads invoice status by ID using an authenticated GET" do
    allow(response).to receive(:body).and_return('{"invoiceId":"invoice_1","status":"created"}')
    expect(http).to receive(:request) do |request|
      expect(request).to be_a(Net::HTTP::Get)
      expect(request.path).to eq("/api/merchant/invoice/status?invoiceId=invoice_1")
      expect(request["X-Token"]).to eq("offline-token")
      response
    end
    expect(client.invoice_status(invoice_id: "invoice_1").fetch("status")).to eq("created")
  end

  it "fetches the configured merchant public key via the authenticated endpoint" do
    allow(response).to receive(:body).and_return('{"key":"base64-key"}')
    expect(http).to receive(:request) do |request|
      expect(request).to be_a(Net::HTTP::Get)
      expect(request.path).to eq("/api/merchant/pubkey")
      expect(request["X-Token"]).to eq("offline-token")
      response
    end
    expect(client.webhook_public_key).to eq("base64-key")
  end

  it "rejects missing public keys" do
    allow(response).to receive(:body).and_return("{}")
    expect { client.webhook_public_key }.to raise_error(described_class::InvalidResponseError)
  end

  it "includes an explicitly configured HTTPS callback only when requested" do
    configured = described_class.new(token: "offline-token", mode: :test,
      webhook_url: "https://merchant.example/webhooks/mono", http_factory: factory)
    expect(http).to receive(:request) do |request|
      expect(JSON.parse(request.body)).to include("webHookUrl" => "https://merchant.example/webhooks/mono")
      response
    end
    configured.create_invoice(amount_minor: 4200, currency: "UAH", reference: "req_1")
  end

  it "rejects invalid webhook callback URLs" do
    ["http://merchant.example/mono", "https://user@merchant.example/mono", "https://merchant.example/mono#fragment", ""].each do |url|
      expect { described_class.new(token: "offline-token", mode: :test, webhook_url: url) }.to raise_error(ArgumentError)
    end
  end

  it "rejects unsupported currency, nonpositive amounts, malformed IDs and unsafe configuration before HTTP" do
    expect(factory).not_to receive(:new)
    expect { client.create_invoice(amount_minor: 0, currency: "UAH", reference: "req_1") }.to raise_error(ArgumentError)
    expect { client.create_invoice(amount_minor: 10, currency: "USD", reference: "req_1") }.to raise_error(ArgumentError)
    expect { client.invoice_status(invoice_id: "bad&query") }.to raise_error(ArgumentError)
    expect { described_class.new(token: "live", mode: :production) }.to raise_error(ArgumentError)
    expect { described_class.new(token: "", mode: :test) }.to raise_error(ArgumentError)
    expect(client.inspect).not_to include("offline-token")
  end

  it "rejects HTTP errors and redirects without exposing provider bodies" do
    allow(response).to receive(:code).and_return("302")
    allow(response).to receive(:body).and_return("sensitive")
    expect { client.invoice_status(invoice_id: "invoice_1") }.to raise_error(described_class::ResponseError, "Mono API returned HTTP 302")
  end

  it "rejects malformed response JSON" do
    allow(response).to receive(:body).and_return("sensitive invalid JSON")
    expect { client.invoice_status(invoice_id: "invoice_1") }.to raise_error(described_class::InvalidResponseError, "Mono returned invalid JSON")
  end

  it "does not repeat a checkout after a timeout" do
    expect(http).to receive(:request).once.and_raise(Net::ReadTimeout, "private")
    expect { client.create_invoice(amount_minor: 4200, currency: "UAH", reference: "req_1") }.to raise_error(described_class::TransportError, "Mono API request failed")
  end
end
