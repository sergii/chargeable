require "spec_helper"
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

  it_behaves_like "a provider", [:amount_hosted_checkout]
  it_behaves_like "an amount-based hosted checkout provider"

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
