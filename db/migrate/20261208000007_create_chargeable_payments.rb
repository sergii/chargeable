class CreateChargeablePayments < ActiveRecord::Migration[8.1]
  def change
    create_table :chargeable_payments do |t|
      t.references :attempt, null: false, index: { unique: true }, foreign_key: { to_table: :chargeable_checkout_attempts }
      t.string :status, null: false
      t.string :provider_status, null: false
      t.bigint :final_amount_minor
      t.datetime :observed_at, precision: 3, null: false
      t.timestamps
      t.check_constraint "status IN ('pending', 'paid', 'failed', 'review_required')", name: "chargeable_payment_status"
      t.check_constraint "final_amount_minor >= 0", name: "chargeable_payment_final_amount"
      t.check_constraint "status != 'paid' OR (final_amount_minor IS NOT NULL AND final_amount_minor > 0)", name: "chargeable_payment_paid_amount"
    end
  end
end
