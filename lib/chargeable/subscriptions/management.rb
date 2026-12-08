module Chargeable
  module Subscriptions
    ChargeObservation = Data.define(:charged_at, :amount_minor, :currency, :provider_status)
    ChargePage = Data.define(:observations, :current_page, :total_pages, :total_items, :items_per_page)

    # Observations are diagnostic evidence, not settled transactions or paid periods.
    def self.read_charges(attempt:, adapter:, date_from:, date_to: nil, page: 1, limit: 20)
      unless adapter.is_a?(Provider) && adapter.supports?(:subscription_charge_history)
        raise UnsupportedCapabilityError, "Subscription charge history is not supported"
      end
      attempt = recurring_attempt!(attempt, adapter)
      read_schedule(attempt: attempt, adapter: adapter)
      result = adapter.subscription_charge_history(external_checkout_id: attempt.external_checkout_id,
        date_from: date_from, date_to: date_to, page: page, limit: limit)
      unless result.is_a?(ChargePage) && result.current_page == page &&
             result.observations.all? { |charge| charge.is_a?(ChargeObservation) &&
               charge.amount_minor == attempt.amount_minor && charge.currency == attempt.currency }
        raise LifecycleError, "Charge observations do not match reserved checkout"
      end
      result
    end

    # Explicitly authorized, no-refund cancellation. Reserve before the remote mutation.
    def self.cancel_schedule(attempt:, adapter:)
      unless adapter.is_a?(Provider) && adapter.supports?(:subscription_schedule_cancel)
        raise UnsupportedCapabilityError, "Subscription cancellation is not supported"
      end
      if Cancellation.connection_pool.with_connection { |connection| connection.transaction_open? }
        raise LifecycleError, "Cancellation must start outside a database transaction"
      end
      attempt = recurring_attempt!(attempt, adapter)
      existing = Cancellation.find_by(attempt: attempt)
      if existing
        raise LifecycleError, "Cancellation identity mismatch" unless existing.external_id == attempt.external_checkout_id
        return existing
      end
      schedule = read_schedule(attempt: attempt, adapter: adapter)
      unless %w[active cancelled].include?(schedule.provider_status)
        raise LifecycleError, "Subscription state requires review before cancellation"
      end

      begin
        command = Cancellation.create!(attempt: attempt, external_id: schedule.external_id,
          status: schedule.provider_status == "cancelled" ? "confirmed" : "unresolved")
      rescue ActiveRecord::RecordNotUnique
        return Cancellation.find_by!(attempt: attempt)
      end
      return command if command.status == "confirmed"

      unless adapter.cancel_subscription_schedule(external_checkout_id: command.external_id) == true
        raise LifecycleError, "Cancellation acknowledgement is invalid"
      end
      command.with_lock { command.update!(status: "acknowledged") unless command.status == "confirmed" }
      confirm_cancellation(attempt: attempt, adapter: adapter)
    end

    # Poll only; never resend a mutation after an ambiguous result.
    def self.confirm_cancellation(attempt:, adapter:)
      unless adapter.is_a?(Provider) && adapter.supports?(:subscription_schedule_cancel)
        raise UnsupportedCapabilityError, "Subscription cancellation is not supported"
      end
      attempt = recurring_attempt!(attempt, adapter)
      command = Cancellation.find_by!(attempt: attempt)
      schedule = read_schedule(attempt: attempt, adapter: adapter)
      unless schedule.external_id == command.external_id
        raise LifecycleError, "Cancellation identity mismatch"
      end
      command.with_lock do
        command.update!(status: "confirmed") if schedule.provider_status == "cancelled"
      end
      command
    end

    def self.recurring_attempt!(attempt, adapter)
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
      attempt
    end
    private_class_method :recurring_attempt!
  end
end
