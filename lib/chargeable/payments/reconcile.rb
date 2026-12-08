module Chargeable
  module Payments
    class ReconciliationError < Chargeable::Error; end

    Snapshot = Data.define(:external_checkout_id, :request_id, :amount_minor, :currency,
      :provider_status, :status, :final_amount_minor, :observed_at)

    # The authenticated provider read is authoritative, not a redirect or webhook alone.
    def self.reconcile(attempt:, adapter:, receipt: nil)
      unless adapter.is_a?(Provider) && adapter.supports?(:payment_confirmation)
        raise UnsupportedCapabilityError, "Payment confirmation is not supported"
      end
      unless attempt.is_a?(Checkout::Attempt) && attempt.persisted?
        raise ReconciliationError, "A persisted checkout attempt is required"
      end
      if Payment.connection_pool.with_connection { |connection| connection.transaction_open? }
        raise ReconciliationError, "Payment reconciliation must start outside a database transaction"
      end

      attempt = Checkout::Attempt.find(attempt.id)
      scope = { provider: adapter.provider_key.to_s, mode: adapter.mode.to_s, account_key: adapter.account_key }
      verify_attempt!(attempt, scope)
      if receipt
        unless receipt.is_a?(Webhooks::Receipt) && receipt.persisted?
          raise ReconciliationError, "A persisted webhook receipt is required"
        end
        receipt = Webhooks::Receipt.find(receipt.id)
        unless scope.all? { |key, value| receipt.public_send(key) == value } &&
               receipt.external_object_id == attempt.external_checkout_id
          raise ReconciliationError, "Webhook scope or invoice mismatch"
        end
        notice = adapter.payment_notice(receipt: receipt)
        verify_snapshot!(notice, attempt)
      end

      external_id = attempt.external_checkout_id
      snapshot = adapter.payment_snapshot(external_checkout_id: external_id)
      verify_snapshot!(snapshot, attempt)
      if notice && (snapshot.observed_at < notice.observed_at ||
          (snapshot.observed_at == notice.observed_at &&
           [snapshot.provider_status, snapshot.final_amount_minor] != [notice.provider_status, notice.final_amount_minor]))
        raise ReconciliationError, "Provider state is behind or conflicts with the verified notice"
      end

      if notice && notice.status == :review_required && snapshot.status == :paid
        snapshot = snapshot.with(status: :review_required)
      end

      attempt.with_lock do
        verify_attempt!(attempt, scope)
        verify_snapshot!(snapshot, attempt)
        payment = Payment.find_or_initialize_by(attempt: attempt)
        attributes = { status: snapshot.status.to_s, provider_status: snapshot.provider_status,
          final_amount_minor: snapshot.final_amount_minor, observed_at: snapshot.observed_at }
        if payment.persisted?
          if payment.observed_at > snapshot.observed_at
            raise ReconciliationError, "Stale provider snapshot"
          end
          # Once a paid invoice needs review, never automatically restore paid status.
          if payment.status == "review_required" || (payment.status == "paid" && snapshot.status != :paid)
            attributes[:status] = "review_required"
          end
          if payment.observed_at == snapshot.observed_at
            return payment if attributes.all? { |key, value| payment.public_send(key) == value }

            # A cancellation may appear without an advancing invoice revision.
            # Allow only a conservative downgrade at the same provider timestamp.
            unless attributes[:status] == "review_required"
              raise ReconciliationError, "Conflicting payment revision"
            end
          end
        end
        payment.update!(attributes)
        payment
      end
    end

    def self.verify_attempt!(attempt, scope)
      unless scope.all? { |key, value| attempt.public_send(key) == value } &&
             attempt.external_checkout_id.present? && attempt.external_kind.nil? && attempt.external_id.nil? &&
             attempt.billing_interval.nil? && attempt.amount_minor.positive?
        raise ReconciliationError, "A matching reserved one-time invoice is required"
      end
    end
    private_class_method :verify_attempt!

    def self.verify_snapshot!(snapshot, attempt)
      unless snapshot.is_a?(Snapshot) && snapshot.external_checkout_id == attempt.external_checkout_id &&
             snapshot.request_id == attempt.request_id && snapshot.amount_minor == attempt.amount_minor &&
             snapshot.currency == attempt.currency && snapshot.observed_at.is_a?(Time) &&
             snapshot.provider_status.is_a?(String) && !snapshot.provider_status.empty? &&
             %i[pending paid failed review_required].include?(snapshot.status) &&
             (snapshot.final_amount_minor.nil? || (snapshot.final_amount_minor.is_a?(Integer) && snapshot.final_amount_minor >= 0)) &&
             (snapshot.status != :paid || snapshot.final_amount_minor == attempt.amount_minor)
        raise ReconciliationError, "Payment snapshot does not match reserved invoice"
      end
    end
    private_class_method :verify_snapshot!
  end
end
