class CreateChargeableSubscriptions < ActiveRecord::Migration[8.1]
  def change
    add_column :chargeable_checkout_attempts, :billing_interval, :string
    add_column :chargeable_checkout_attempts, :interval_count, :integer

    create_table :chargeable_subscriptions do |t|
      t.references :attempt, null: false, foreign_key: { to_table: :chargeable_checkout_attempts }, index: { unique: true }
      t.references :last_receipt, foreign_key: { to_table: :chargeable_webhook_receipts }, index: { unique: true }
      t.string :provider, null: false
      t.string :mode, null: false
      t.string :account_key, null: false
      t.string :external_id, null: false
      t.string :external_customer_id, null: false
      t.string :external_product_id, null: false
      t.string :status, null: false, default: "awaiting_payment"
      t.datetime :current_period_start, precision: 3
      t.datetime :current_period_end, precision: 3
      t.datetime :last_event_at, precision: 3
      t.datetime :canceled_at, precision: 3
      t.string :last_transaction_id
      t.timestamps
      t.index %i[provider mode account_key external_id], unique: true, name: "idx_chargeable_subscription_external"
      t.check_constraint "mode IN ('test', 'production')", name: "chargeable_subscription_mode"
      t.check_constraint "status IN ('awaiting_payment', 'active', 'canceled')", name: "chargeable_subscription_status"
      t.check_constraint "(current_period_start IS NULL AND current_period_end IS NULL) OR (current_period_start IS NOT NULL AND current_period_end IS NOT NULL AND current_period_end > current_period_start)", name: "chargeable_subscription_period"
    end
  end
end
