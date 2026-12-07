require "rails_helper"

RSpec.describe Chargeable::Customers::Identity do
  around do |example|
    ActiveRecord::Base.transaction(requires_new: true) do
      example.run
      raise ActiveRecord::Rollback
    end
  end

  let(:identity) { described_class.create!(reference: "account:123") }
  let(:scope) { { provider: "creem", mode: "test", account_key: "merchant-a" } }

  it "uses an opaque application-owned billing reference" do
    expect(identity.reload.reference).to eq("account:123")
    expect(described_class.new(reference: identity.reference)).not_to be_valid
    expect(described_class.new(reference: "")).not_to be_valid
  end

  it "resolves only the exact provider, mode and merchant account" do
    mapping = identity.provider_mappings.create!(**scope, external_id: "cust_test")
    identity.provider_mappings.create!(**scope.merge(mode: "production"), external_id: "cust_live")
    identity.provider_mappings.create!(**scope.merge(account_key: "merchant-b"), external_id: "cust_test")
    expect(identity.provider_mapping(**scope)).to eq(mapping)
    expect(identity.provider_mapping(**scope.merge(account_key: "missing"))).to be_nil
    expect(identity.provider_mapping(**scope.merge(provider: "other"))).to be_nil
  end

  it "prevents multiple external identities within a scope" do
    identity.provider_mappings.create!(**scope, external_id: "cust_test")
    duplicate = identity.provider_mappings.new(**scope, external_id: "cust_other")
    expect(duplicate).not_to be_valid
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "prevents an external customer from belonging to two billing identities" do
    identity.provider_mappings.create!(**scope, external_id: "cust_test")
    other = described_class.create!(reference: "account:456")
    duplicate = other.provider_mappings.new(**scope, external_id: "cust_test")
    expect(duplicate).not_to be_valid
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "does not delete an identity with provider mappings" do
    identity.provider_mappings.create!(**scope, external_id: "cust_test")
    expect { identity.destroy! }.to raise_error(ActiveRecord::DeleteRestrictionError)
  end
end
