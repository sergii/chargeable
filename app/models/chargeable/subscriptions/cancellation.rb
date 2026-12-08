module Chargeable
  module Subscriptions
    class Cancellation < Chargeable::ApplicationRecord
      self.table_name = "chargeable_subscription_cancellations"

      belongs_to :attempt, class_name: "Chargeable::Checkout::Attempt"
      validates :external_id, presence: true
      validates :status, inclusion: { in: %w[unresolved acknowledged confirmed] }
    end
  end
end
