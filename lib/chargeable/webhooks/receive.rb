module Chargeable
  module Webhooks
    class ConflictingEventError < Chargeable::Error; end

    def self.receive(adapter:, raw_body:, signature:)
      unless adapter.is_a?(Chargeable::Provider) && adapter.supports?(:webhook_verification)
        raise UnsupportedCapabilityError, "Webhook verification is not supported"
      end

      event = adapter.verify_webhook(raw_body: raw_body, signature: signature)
      receipt = Receipt.create_or_find_by!(
        provider: adapter.provider_key, mode: adapter.mode, account_key: adapter.account_key, external_id: event.id
      ) do |record|
        record.event_type = event.type
        record.external_object_id = event.external_object_id
        record.occurred_at = event.occurred_at
        record.body_digest = event.digest
        record.data = event.data
      end
      unless receipt.body_digest == event.digest
        raise ConflictingEventError, "Webhook event ID reused with a different body"
      end

      receipt
    end
  end
end
