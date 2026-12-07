class CreateChargeableCatalog < ActiveRecord::Migration[8.1]
  def change
    create_table :chargeable_products do |t|
      t.string :key, null: false
      t.string :name, null: false
      t.timestamps
      t.index :key, unique: true
    end

    create_table :chargeable_prices do |t|
      t.references :product, null: false, foreign_key: { to_table: :chargeable_products }
      t.string :key, null: false
      t.string :currency, limit: 3, null: false
      t.bigint :amount_minor, null: false
      t.string :billing_interval
      t.integer :interval_count
      t.timestamps
      t.index :key, unique: true
      t.check_constraint "amount_minor >= 0", name: "chargeable_price_nonnegative"
      t.check_constraint "(billing_interval IS NULL AND interval_count IS NULL) OR (billing_interval IS NOT NULL AND billing_interval IN ('day', 'week', 'month', 'year') AND interval_count IS NOT NULL AND interval_count > 0)", name: "chargeable_price_interval"
    end

    create_table :chargeable_price_provider_mappings do |t|
      t.references :price, null: false, foreign_key: { to_table: :chargeable_prices }
      t.string :provider, null: false
      t.string :mode, null: false
      t.string :account_key, null: false
      t.string :external_kind, null: false
      t.string :external_id, null: false
      t.timestamps

      t.index %i[price_id provider mode account_key], unique: true, name: "idx_chargeable_mapping_local"
      t.index %i[provider mode account_key external_kind external_id], unique: true, name: "idx_chargeable_mapping_external"
      t.check_constraint "mode IN ('test', 'production')", name: "chargeable_mapping_mode"
      t.check_constraint "external_kind IN ('product', 'price')", name: "chargeable_mapping_kind"
    end
  end
end
