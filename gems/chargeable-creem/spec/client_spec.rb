require "spec_helper"

RSpec.describe Chargeable::Creem::Client do
  let(:factory) { double("HTTP factory") }
  let(:http) { double("HTTP connection").as_null_object }
  let(:response) { instance_double(Net::HTTPResponse, code: "201", body: '{"id":"ch_test","checkout_url":"https://checkout.creem.io/ch_test"}') }
  let(:client) { described_class.new(api_key: "test-key", http_factory: factory) }

  before do
    allow(factory).to receive(:new).with("test-api.creem.io", 443).and_return(http)
    allow(http).to receive(:start).and_yield(http)
    allow(http).to receive(:request).and_return(response)
  end

  it "creates checkout requests against the test API by default" do
    expect(http).to receive(:use_ssl=).with(true)
    expect(http).to receive(:verify_mode=).with(OpenSSL::SSL::VERIFY_PEER)
    expect(http).to receive(:max_retries=).with(0)
    expect(http).to receive(:request) do |request|
      expect(request.path).to eq("/v1/checkouts")
      expect(request["x-api-key"]).to eq("test-key")
      expect(JSON.parse(request.body)).to eq("product_id" => "prod_test", "request_id" => "local-123")
      response
    end
    expect(client.create_checkout(product_id: "prod_test", request_id: "local-123").fetch("id")).to eq("ch_test")
  end

  it "includes an existing customer ID in the documented nested object" do
    expect(http).to receive(:request) do |request|
      expect(JSON.parse(request.body)).to eq("product_id" => "prod_test", "customer" => { "id" => "cust_existing" })
      response
    end
    client.create_checkout(product_id: "prod_test", customer_id: "cust_existing")
  end

  it "requires explicit production selection" do
    expect(factory).to receive(:new).with("api.creem.io", 443).and_return(http)
    described_class.new(api_key: "test-key", mode: :production, http_factory: factory).create_checkout(product_id: "prod_test")
  end

  it "rejects invalid configuration and inputs" do
    expect { described_class.new(api_key: "") }.to raise_error(ArgumentError)
    expect { described_class.new(api_key: "test", mode: :unknown) }.to raise_error(ArgumentError)
    expect { client.create_checkout(product_id: "") }.to raise_error(ArgumentError)
    expect { client.create_checkout(product_id: "prod_test", request_id: "") }.to raise_error(ArgumentError)
    expect { client.create_checkout(product_id: "prod_test", customer_id: "") }.to raise_error(ArgumentError)
    expect(client.inspect).not_to include("test-key")
  end

  it "raises a sanitized HTTP error without following redirects" do
    allow(response).to receive(:code).and_return("302")
    allow(response).to receive(:body).and_return("sensitive provider response")
    expect { client.create_checkout(product_id: "prod_test") }.to raise_error(described_class::ResponseError, "Creem API returned HTTP 302")
  end

  it "rejects invalid JSON without including the original payload" do
    allow(response).to receive(:body).and_return("sensitive invalid JSON")
    expect { client.create_checkout(product_id: "prod_test") }.to raise_error(described_class::InvalidResponseError, "Creem API returned invalid JSON")
  end

  it "rejects a successful response that is not an object" do
    allow(response).to receive(:body).and_return("[]")
    expect { client.create_checkout(product_id: "prod_test") }.to raise_error(described_class::InvalidResponseError)
  end

  it "does not retry or expose transport error details" do
    expect(http).to receive(:request).once.and_raise(Net::ReadTimeout, "sensitive details")
    expect { client.create_checkout(product_id: "prod_test") }.to raise_error(described_class::TransportError, "Creem API request failed")
  end
end
