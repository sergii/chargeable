require "rails_helper"

RSpec.describe "Catalog persistence" do
  around do |example|
    ActiveRecord::Base.transaction(requires_new: true) do
      example.run
      raise ActiveRecord::Rollback
    end
  end

  let(:product) { Chargeable::Catalog::Product.create!(key: "pro", name: "Pro") }
  let(:price) { product.prices.create!(key: "pro-monthly", currency: "USD", amount_minor: 2900, billing_interval: "month", interval_count: 1) }

  it "persists a product and its recurring price" do
    expect(price.reload.product).to eq(product)
    expect(price.amount_minor).to eq(2900)
    expect(price).to be_recurring
  end

  it "supports one-time prices" do
    one_time = product.prices.create!(key: "lifetime", currency: "EUR", amount_minor: 10000)
    expect(one_time).not_to be_recurring
  end

  it "rejects invalid amounts and billing periods" do
    price.amount_minor = -1
    expect(price).not_to be_valid
    price.amount_minor = 2900
    price.interval_count = nil
    expect(price).not_to be_valid
    price.billing_interval = nil
    price.interval_count = 1
    expect(price).not_to be_valid
  end

  it "resolves mappings by provider, environment and account" do
    test_mapping = price.provider_mappings.create!(provider: "creem", mode: "test", account_key: "merchant-a", external_kind: "product", external_id: "prod_test")
    price.provider_mappings.create!(provider: "creem", mode: "production", account_key: "merchant-a", external_kind: "product", external_id: "prod_live")
    price.provider_mappings.create!(provider: "creem", mode: "test", account_key: "merchant-b", external_kind: "product", external_id: "prod_test")
    expect(price.provider_mapping(provider: "creem", mode: "test", account_key: "merchant-a")).to eq(test_mapping)
    expect { price.provider_mapping(provider: "creem", mode: "test", account_key: "missing") }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "rejects ambiguous mappings at the database boundary" do
    attributes = { provider: "creem", mode: "test", account_key: "merchant-a", external_kind: "product", external_id: "prod_test" }
    price.provider_mappings.create!(attributes)
    duplicate = price.provider_mappings.new(attributes.merge(external_id: "prod_other"))
    expect(duplicate).not_to be_valid
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "prevents the same external object from mapping to multiple local prices" do
    attributes = { provider: "creem", mode: "test", account_key: "merchant-a", external_kind: "product", external_id: "prod_test" }
    price.provider_mappings.create!(attributes)
    other = product.prices.create!(key: "pro-yearly", currency: "USD", amount_minor: 29000, billing_interval: "year", interval_count: 1)
    expect(other.provider_mappings.new(attributes)).not_to be_valid
  end

  it "restricts deletion of mapped prices and products" do
    price.provider_mappings.create!(provider: "creem", mode: "test", account_key: "merchant-a", external_kind: "product", external_id: "prod_test")
    expect { price.destroy! }.to raise_error(ActiveRecord::DeleteRestrictionError)
    expect { product.destroy! }.to raise_error(ActiveRecord::DeleteRestrictionError)
  end
end
