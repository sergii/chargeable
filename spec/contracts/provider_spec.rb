RSpec.shared_examples "a provider" do
  it "reports capabilities explicitly" do
    expect(subject.capabilities).to be_an(Array)
    expect(subject.supports?(:nonexistent)).to be(false)
  end

  it "rejects unsupported checkout operations" do
    unless subject.supports?(:checkout)
      expect { subject.create_checkout(customer_reference: "account-1", price_reference: "pro") }
        .to raise_error(Chargeable::UnsupportedCapabilityError)
    end
  end
end

RSpec.describe Chargeable::Providers::Fake do
  it_behaves_like "a provider"

  it "produces an explicitly simulated checkout" do
    result = subject.create_checkout(customer_reference: "account-1", price_reference: "pro")
    expect(result).to be_a(Chargeable::Checkout::Session)
    expect(result.simulated).to be(true)
    expect(result.id).to start_with("fake_")
    expect(result.customer_reference).to eq("account-1")
    expect(result.price_reference).to eq("pro")
  end

  it "rejects blank references" do
    expect { subject.create_checkout(customer_reference: "", price_reference: "pro") }
      .to raise_error(ArgumentError)
  end
end

RSpec.describe Chargeable::Creem::Adapter do
  subject { described_class.new(client: Chargeable::Creem::Client.new(api_key: "offline-test"), account_key: "merchant") }

  it_behaves_like "a provider"

  it "registers the adapter with only the hosted checkout capability" do
    expect(Chargeable.providers.fetch(:creem)).to eq(described_class)
    expect(subject.capabilities).to eq([:hosted_checkout])
  end
end
