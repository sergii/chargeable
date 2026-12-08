module Chargeable
  module Subscriptions
    Schedule = Data.define(:external_id, :provider_status, :amount_minor, :currency,
      :billing_interval, :interval_count, :next_charge_at, :total_paid, :total_failed)

    # Schedule information is not evidence of a paid billing period.
    def self.read_schedule(attempt:, adapter:)
      unless adapter.is_a?(Provider) && adapter.supports?(:subscription_schedule_read)
        raise UnsupportedCapabilityError, "Subscription schedule read is not supported"
      end
      unless attempt.is_a?(Checkout::Attempt) && attempt.persisted?
        raise LifecycleError, "A persisted checkout attempt is required"
      end
      attempt = Checkout::Attempt.find(attempt.id)
      scope = { provider: adapter.provider_key.to_s, mode: adapter.mode.to_s, account_key: adapter.account_key }
      unless scope.all? { |key, value| attempt.public_send(key) == value } &&
             attempt.external_checkout_id.present? && attempt.external_kind.nil? && attempt.external_id.nil? &&
             attempt.billing_interval.present? && attempt.interval_count.to_i.positive?
        raise LifecycleError, "A matching recurring checkout is required"
      end

      schedule = adapter.subscription_schedule(external_checkout_id: attempt.external_checkout_id)
      unless schedule.is_a?(Schedule) && schedule.external_id == attempt.external_checkout_id &&
             schedule.amount_minor == attempt.amount_minor && schedule.currency == attempt.currency &&
             schedule.billing_interval == attempt.billing_interval && schedule.interval_count == attempt.interval_count
        raise LifecycleError, "Subscription schedule does not match reserved checkout"
      end
      schedule
    end
  end
end
