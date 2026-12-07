class CreateChargeableCheckoutAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :chargeable_checkout_attempts do |t|
      t.references :identity, null: false, foreign_key: { to_table: :chargeable_customer_identities }
      t.references :price, null: false, foreign_key: { to_table: :chargeable_prices }
      t.references :completion_receipt, foreign_key: { to_table: :chargeable_webhook_receipts }, index: { unique: true }
      t.string :provider, null: false
      t.string :mode, null: false
      t.string :account_key, null: false
      t.string :request_id, null: false
      t.string :external_kind, null: false
      t.string :external_id, null: false
      t.string :external_customer_id
      t.string :external_checkout_id
      t.string :currency, limit: 3, null: false
      t.bigint :amount_minor, null: false
      t.timestamps

      t.index %i[provider mode account_key request_id], unique: true, name: "idx_chargeable_checkout_request"
      t.index %i[provider mode account_key external_checkout_id], unique: true, name: "idx_chargeable_checkout_external"
      t.check_constraint "mode IN ('test', 'production')", name: "chargeable_checkout_mode"
      t.check_constraint "amount_minor >= 0", name: "chargeable_checkout_amount"
    end
  end
end
