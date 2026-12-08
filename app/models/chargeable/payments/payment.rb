module Chargeable
  module Payments
    class Payment < Chargeable::ApplicationRecord
      self.table_name = "chargeable_payments"

      belongs_to :attempt, class_name: "Chargeable::Checkout::Attempt"
      validates :status, inclusion: { in: %w[pending paid failed review_required] }
      validates :provider_status, :observed_at, presence: true
      validates :final_amount_minor, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
      validate :paid_amount_matches_attempt

      private

      def paid_amount_matches_attempt
        return unless status == "paid"
        unless attempt && final_amount_minor == attempt.amount_minor && final_amount_minor.to_i.positive?
          errors.add(:final_amount_minor, "must match the reserved amount for a paid payment")
        end
      end
    end
  end
end
