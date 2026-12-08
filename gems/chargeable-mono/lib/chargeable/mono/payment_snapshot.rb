require "time"

module Chargeable
  module Mono
    module PaymentSnapshot
      def self.normalize(data:, observed_at: nil, invoice_id: nil)
        unless data.is_a?(Hash)
          raise Payments::ReconciliationError, "Invalid Mono invoice snapshot"
        end
        invoice_id ||= data["invoiceId"]
        reference = data["reference"]
        amount = data["amount"]
        final_amount = data["finalAmount"]
        provider_status = data["status"]
        unless [invoice_id, reference].all? { |value| value.is_a?(String) && value.match?(/\A[a-zA-Z0-9_-]{1,128}\z/) } &&
               amount.is_a?(Integer) && amount.between?(1, 2**63 - 1) &&
               (final_amount.nil? || (final_amount.is_a?(Integer) && final_amount.between?(0, 2**63 - 1))) &&
               data["ccy"].is_a?(Integer) && data["ccy"] == 980 && provider_status.is_a?(String) && provider_status.match?(/\A[a-z_]{1,64}\z/)
          raise Payments::ReconciliationError, "Invalid Mono invoice snapshot"
        end

        unless observed_at
          timestamp = data["modifiedDate"]
          unless timestamp.is_a?(String) && timestamp.match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?(?:Z|[+-]\d{2}:\d{2})\z/)
            raise Payments::ReconciliationError, "Invalid Mono revision timestamp"
          end
          observed_at = Time.iso8601(timestamp).utc
        end
        unless observed_at.is_a?(Time) && observed_at.year.between?(1970, 9999)
          raise Payments::ReconciliationError, "Invalid Mono revision timestamp"
        end

        cancellations = data["cancelList"]
        status = if data["cancellation_present"] == true || (!cancellations.nil? && cancellations != [])
          :review_required
        else
          case provider_status
          when "success"
            final_amount == amount ? :paid : :review_required
          when "created", "processing"
            :pending
          when "failure", "expired"
            :failed
          else
            :review_required
          end
        end

        Payments::Snapshot.new(external_checkout_id: invoice_id, request_id: reference, amount_minor: amount,
          currency: "UAH", provider_status: provider_status, status: status,
          final_amount_minor: final_amount, observed_at: observed_at)
      rescue ArgumentError
        raise Payments::ReconciliationError, "Invalid Mono invoice snapshot", cause: nil
      end
    end
  end
end
