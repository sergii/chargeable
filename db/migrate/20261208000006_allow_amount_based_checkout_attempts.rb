class AllowAmountBasedCheckoutAttempts < ActiveRecord::Migration[8.1]
  def change
    change_column_null :chargeable_checkout_attempts, :external_kind, true
    change_column_null :chargeable_checkout_attempts, :external_id, true
    add_check_constraint :chargeable_checkout_attempts,
      "(external_kind IS NULL AND external_id IS NULL) OR (external_kind IS NOT NULL AND external_id IS NOT NULL)",
      name: "chargeable_checkout_mapping_pair"
  end
end
