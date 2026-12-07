require "rails_helper"

RSpec.describe Chargeable::Engine do
  it "loads as an isolated Rails engine" do
    expect(described_class).to be < Rails::Engine
    expect(described_class.isolated?).to be(true)
    expect(Rails.application).to be_a(Rails::Application)
  end
end
