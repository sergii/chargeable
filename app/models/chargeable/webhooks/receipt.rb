module Chargeable
  module Webhooks
    class Receipt < Chargeable::ApplicationRecord
      self.table_name = "chargeable_webhook_receipts"

      validates :provider, :account_key, :external_id, :event_type, :external_object_id, :occurred_at, :body_digest, presence: true
      validates :mode, inclusion: { in: %w[test production] }
    end
  end
end
