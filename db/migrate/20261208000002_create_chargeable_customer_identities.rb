class CreateChargeableCustomerIdentities < ActiveRecord::Migration[8.1]
  def change
    create_table :chargeable_customer_identities do |t|
      t.string :reference, null: false
      t.timestamps
      t.index :reference, unique: true
    end

    create_table :chargeable_customer_provider_mappings do |t|
      t.references :identity, null: false, foreign_key: { to_table: :chargeable_customer_identities }
      t.string :provider, null: false
      t.string :mode, null: false
      t.string :account_key, null: false
      t.string :external_id, null: false
      t.timestamps
      t.index %i[identity_id provider mode account_key], unique: true, name: "idx_chargeable_customer_local"
      t.index %i[provider mode account_key external_id], unique: true, name: "idx_chargeable_customer_external"
      t.check_constraint "mode IN ('test', 'production')", name: "chargeable_customer_mode"
    end
  end
end
