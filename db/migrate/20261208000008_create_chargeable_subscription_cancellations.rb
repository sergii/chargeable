class CreateChargeableSubscriptionCancellations < ActiveRecord::Migration[8.1]
  def change
    create_table :chargeable_subscription_cancellations do |t|
      t.references :attempt, null: false, index: { unique: true }, foreign_key: { to_table: :chargeable_checkout_attempts }
      t.string :external_id, null: false
      t.string :status, null: false, default: "unresolved"
      t.timestamps
      t.check_constraint "status IN ('unresolved', 'acknowledged', 'confirmed')", name: "chargeable_subscription_cancellation_status"
    end
  end
end
