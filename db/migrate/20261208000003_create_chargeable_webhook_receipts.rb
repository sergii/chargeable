class CreateChargeableWebhookReceipts < ActiveRecord::Migration[8.1]
  def change
    create_table :chargeable_webhook_receipts do |t|
      t.string :provider, null: false
      t.string :mode, null: false
      t.string :account_key, null: false
      t.string :external_id, null: false
      t.string :event_type, null: false
      t.string :external_object_id, null: false
      t.datetime :occurred_at, null: false, precision: 3
      t.string :body_digest, null: false, limit: 64
      t.json :data, null: false
      t.timestamps
      t.index %i[provider mode account_key external_id], unique: true, name: "idx_chargeable_webhook_event"
      t.check_constraint "mode IN ('test', 'production')", name: "chargeable_webhook_mode"
    end
  end
end
