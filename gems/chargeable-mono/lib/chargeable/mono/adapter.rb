require "uri"

module Chargeable
  module Mono
    class Adapter < Chargeable::Provider
      attr_reader :account_key

      def initialize(client:, account_key:, webhook_public_key: nil, experimental_charge_history: false)
        raise ArgumentError, "A test-mode client is required" unless client.mode == :test
        unless account_key.is_a?(String) && !account_key.strip.empty?
          raise ArgumentError, "Account key is required"
        end

        @client = client
        @experimental_charge_history = experimental_charge_history == true
        @account_key = account_key.dup.freeze
        @webhook_verifier = WebhookVerifier.new(public_key: webhook_public_key) unless webhook_public_key.nil?
      end

      def provider_key = :mono
      def mode = @client.mode
      def capabilities
        result = [:amount_hosted_checkout, :amount_recurring_checkout, :subscription_schedule_read, :subscription_schedule_cancel]
        result << :subscription_charge_history if @experimental_charge_history
        result << :webhook_verification if @webhook_verifier
        result << :payment_confirmation
        result.freeze
      end

      def verify_webhook(raw_body:, signature:)
        return super unless @webhook_verifier

        @webhook_verifier.verify(raw_body: raw_body, signature: signature)
      end

      def create_amount_checkout(customer_reference:, price_reference:, amount_minor:, currency:, request_id:)
        unless [customer_reference, price_reference].all? { |value| value.is_a?(String) && !value.strip.empty? }
          raise ArgumentError, "Customer and price references are required"
        end

        data = @client.create_invoice(amount_minor: amount_minor, currency: currency, reference: request_id)
        unless data.is_a?(Hash) && data["invoiceId"].is_a?(String) &&
               data["invoiceId"].match?(/\A[a-zA-Z0-9_-]{1,128}\z/) && valid_page_url?(data["pageUrl"])
          raise Client::InvalidResponseError, "Mono returned an invalid invoice checkout"
        end

        Checkout::HostedSession.new(
          id: data["invoiceId"], customer_reference: customer_reference, price_reference: price_reference,
          provider: provider_key, mode: mode, account_key: account_key, request_id: request_id, url: data["pageUrl"]
        )
      end

      def create_recurring_checkout(customer_reference:, price_reference:, amount_minor:, currency:, billing_interval:, interval_count:, request_id:)
        unless [customer_reference, price_reference, request_id].all? { |value| value.is_a?(String) && !value.strip.empty? }
          raise ArgumentError, "Customer, price and request references are required"
        end
        data = @client.create_subscription(amount_minor: amount_minor, currency: currency,
          billing_interval: billing_interval, interval_count: interval_count)
        unless data.is_a?(Hash) && data["subscriptionId"].is_a?(String) &&
               data["subscriptionId"].match?(/\A[a-zA-Z0-9_-]{1,128}\z/) && valid_page_url?(data["pageUrl"])
          raise Client::InvalidResponseError, "Mono returned an invalid subscription checkout"
        end
        Checkout::HostedSession.new(id: data["subscriptionId"], customer_reference: customer_reference,
          price_reference: price_reference, provider: provider_key, mode: mode,
          account_key: account_key, request_id: request_id, url: data["pageUrl"])
      end

      def subscription_schedule(external_checkout_id:)
        ScheduleSnapshot.normalize(@client.subscription_status(subscription_id: external_checkout_id))
      end

      def subscription_charge_history(external_checkout_id:, date_from:, date_to: nil, page: 1, limit: 20)
        return super unless supports?(:subscription_charge_history)
        data = @client.subscription_payments(subscription_id: external_checkout_id, date_from: date_from,
          date_to: date_to, page: page, limit: limit)
        ChargeHistory.normalize(data, page: page, limit: limit, date_from: date_from, date_to: date_to)
      end

      def cancel_subscription_schedule(external_checkout_id:)
        @client.cancel_subscription(subscription_id: external_checkout_id)
      end

      def payment_snapshot(external_checkout_id:)
        PaymentSnapshot.normalize(data: @client.invoice_status(invoice_id: external_checkout_id))
      end

      def payment_notice(receipt:)
        unless receipt && receipt.event_type == "invoice.status"
          raise Payments::ReconciliationError, "Invalid Mono payment notice"
        end
        PaymentSnapshot.normalize(data: receipt.data, observed_at: receipt.occurred_at.to_time.utc,
          invoice_id: receipt.external_object_id)
      end

      private

      def valid_page_url?(value)
        return false unless value.is_a?(String)

        uri = URI.parse(value)
        uri.is_a?(URI::HTTPS) && uri.host == "pay.mbnk.biz" && uri.port == 443 &&
          uri.userinfo.nil? && uri.path.start_with?("/") && uri.path.size > 1 && !uri.path.include?("\\")
      rescue URI::InvalidURIError
        false
      end
    end
  end
end
