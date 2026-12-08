require "spec_helper"
require "chargeable-mono"
require_relative "../../../spec/contracts/shared/provider"

RSpec.describe Chargeable::Mono::Adapter do
  it_behaves_like "a provider", []

  it "registers the Mono provider explicitly" do
    expect(Chargeable.providers.fetch(:mono)).to eq(described_class)
    expect(subject.provider_key).to eq(:mono)
  end
end
