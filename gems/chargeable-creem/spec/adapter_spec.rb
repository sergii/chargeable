require "spec_helper"

RSpec.describe Chargeable::Creem::Adapter do
  let(:client) { instance_double(Chargeable::Creem::Client, mode: :test) }
  let(:adapter) { described_class.new(client: client, account_key: "merchant") }
  let(:response) { { "id" => "ch_example", "mode" => "test", "status" => "pending", "checkout_url" => "https://checkout.creem.io/ch_example" } }
  let(:arguments) { { customer_reference: "account-1", price_reference: "pro-monthly", external_kind: "product", external_id: "prod_example", request_id: "request-1" } }

  it "normalizes checkout without granting access or sending the local customer reference" do
    expect(client).to receive(:create_checkout).with(product_id: "prod_example", request_id: "request-1").and_return(response)
    result = adapter.create_hosted_checkout(**arguments)
    expect(result).to be_a(Chargeable::Checkout::HostedSession)
    expect(result.to_h).to include(id: "ch_example", customer_reference: "account-1", price_reference: "pro-monthly", provider: :creem, mode: :test, account_key: "merchant", request_id: "request-1", url: "https://checkout.creem.io/ch_example")
    expect(result.status).to eq(:pending)
    expect(result.simulated).to be(false)
  end

  it "passes an existing external customer ID to the client" do
    expect(client).to receive(:create_checkout).with(product_id: "prod_example", request_id: "request-1", customer_id: "cust_existing").and_return(response)
    expect(adapter.create_hosted_checkout(**arguments, external_customer_id: "cust_existing").status).to eq(:pending)
  end

  it "rejects non-product mappings before making an API call" do
    expect(client).not_to receive(:create_checkout)
    expect { adapter.create_hosted_checkout(**arguments.merge(external_kind: "price")) }.to raise_error(ArgumentError)
  end

  it "rejects wrong response modes or statuses" do
    [response.merge("mode" => "production"), response.merge("status" => "completed")].each do |invalid|
      allow(client).to receive(:create_checkout).and_return(invalid)
      expect { adapter.create_hosted_checkout(**arguments) }.to raise_error(Chargeable::Creem::Client::InvalidResponseError)
    end
  end

  it "maps the production wire mode prod to the internal production scope" do
    allow(client).to receive(:mode).and_return(:production)
    allow(client).to receive(:create_checkout).and_return(response.merge("mode" => "prod"))
    expect(adapter.create_hosted_checkout(**arguments).mode).to eq(:production)
    allow(client).to receive(:create_checkout).and_return(response.merge("mode" => "test"))
    expect { adapter.create_hosted_checkout(**arguments) }.to raise_error(Chargeable::Creem::Client::InvalidResponseError)
  end

  it "rejects an echoed request or product mismatch" do
    [response.merge("request_id" => "other"), response.merge("product" => { "id" => "other" })].each do |invalid|
      allow(client).to receive(:create_checkout).and_return(invalid)
      expect { adapter.create_hosted_checkout(**arguments) }.to raise_error(Chargeable::Creem::Client::InvalidResponseError)
    end
  end

  it "rejects missing IDs and unsafe redirect URLs" do
    invalid_responses = [
      response.merge("id" => nil),
      response.merge("checkout_url" => "http://checkout.creem.io/a"),
      response.merge("checkout_url" => "https://checkout.creem.io.evil.example/a"),
      response.merge("checkout_url" => "https://evil.example@checkout.creem.io/a"),
      response.merge("checkout_url" => "https://checkout.creem.io:444/a"),
      response.merge("checkout_url" => nil)
    ]
    invalid_responses.each do |invalid|
      allow(client).to receive(:create_checkout).and_return(invalid)
      expect { adapter.create_hosted_checkout(**arguments) }.to raise_error(Chargeable::Creem::Client::InvalidResponseError)
    end
  end
end
