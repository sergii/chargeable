RSpec.describe Chargeable::ProviderRegistry do
  subject(:registry) { described_class.new }

  it "registers and resolves a provider" do
    registry.register(:fake, Chargeable::Providers::Fake)
    expect(registry.fetch(:fake)).to eq(Chargeable::Providers::Fake)
  end

  it "rejects unknown providers" do
    expect { registry.fetch(:missing) }.to raise_error(Chargeable::UnknownProviderError)
  end

  it "rejects conflicting registrations" do
    registry.register(:test, Chargeable::Providers::Fake)
    expect { registry.register(:test, Chargeable::Creem::Adapter) }.to raise_error(Chargeable::DuplicateProviderError)
  end

  it "allows idempotent registration" do
    2.times { registry.register(:fake, Chargeable::Providers::Fake) }
    expect(registry.fetch(:fake)).to eq(Chargeable::Providers::Fake)
  end

  it "rejects an unrelated class" do
    expect { registry.register(:invalid, String) }.to raise_error(ArgumentError)
  end
end
