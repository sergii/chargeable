require "uri"
require "time"

module Chargeable
  module Creem
    class Adapter < Chargeable::Provider
      attr_reader :account_key

      def initialize(client:, account_key:, webhook_secret: nil)
        unless %i[test production].include?(client.mode)
          raise ArgumentError, "A configured Creem client is required"
        end
        unless account_key.is_a?(String) && !account_key.strip.empty?
          raise ArgumentError, "Account key is required"
        end

        @client = client
        @account_key = account_key.dup.freeze
        @webhook_verifier = WebhookVerifier.new(secret: webhook_secret, mode: mode) unless webhook_secret.nil?
      end

      def provider_key = :creem
      def mode = @client.mode
      def capabilities
        (@webhook_verifier ? [:hosted_checkout, :webhook_verification, :checkout_correlation, :subscription_lifecycle] : [:hosted_checkout]).freeze
      end

      def verify_webhook(raw_body:, signature:)
        return super unless @webhook_verifier

        @webhook_verifier.verify(raw_body: raw_body, signature: signature)
      end

      def checkout_completion(receipt:)
        return super unless supports?(:checkout_correlation)

        data = receipt.data
        order = data.is_a?(Hash) ? data["order"] : nil
        unless receipt.event_type == "checkout.completed" && data.is_a?(Hash) &&
               data["status"] == "completed" && order.is_a?(Hash) && order["status"] == "paid" &&
               [data["request_id"], receipt.external_object_id, data["customer_id"], data["product_id"], order["id"]].all? { |value| value.is_a?(String) && !value.strip.empty? } &&
               order["customer"] == data["customer_id"] && order["product"] == data["product_id"] &&
               order["amount"].is_a?(Integer) && order["amount"] >= 0 &&
               order["currency"].is_a?(String) && order["currency"].match?(/\A[A-Z]{3}\z/)
          raise Checkout::CorrelationError, "Incomplete or inconsistent Creem checkout completion"
        end

        Checkout::Completion.new(
          request_id: data["request_id"], checkout_id: receipt.external_object_id,
          external_kind: "product", external_id: data["product_id"], customer_id: data["customer_id"],
          amount_minor: order["amount"], currency: order["currency"]
        )
      end

      def subscription_origin(receipt:)
        return super unless supports?(:subscription_lifecycle)

        completion = checkout_completion(receipt: receipt)
        data = receipt.data
        nested = data["subscription"]
        unless data.dig("order", "type") == "recurring" && nested.is_a?(Hash) &&
               nested["id"].is_a?(String) && !nested["id"].strip.empty? &&
               nested["id"] == data["subscription_id"] && nested["customer"] == completion.customer_id &&
               nested["product"] == completion.external_id && nested["status"] == "active"
          raise Subscriptions::LifecycleError, "Invalid recurring subscription origin"
        end

        Subscriptions::Origin.new(subscription_id: nested["id"], customer_id: completion.customer_id, product_id: completion.external_id)
      end

      def subscription_change(receipt:)
        return super unless supports?(:subscription_lifecycle)

        data = receipt.data
        unless data.is_a?(Hash) && [receipt.external_object_id, data["customer_id"], data["product_id"]].all? { |value| value.is_a?(String) && !value.strip.empty? }
          raise Subscriptions::LifecycleError, "Incomplete subscription identity"
        end

        attributes = { subscription_id: receipt.external_object_id, customer_id: data["customer_id"], product_id: data["product_id"] }
        case receipt.event_type
        when "subscription.paid"
          unless data["status"] == "active" && data["last_transaction_id"].is_a?(String) && !data["last_transaction_id"].strip.empty?
            raise Subscriptions::LifecycleError, "Invalid paid subscription event"
          end
          Subscriptions::Change.new(**attributes, kind: :paid, period_start: parse_event_time(data["current_period_start_date"]),
                                    period_end: parse_event_time(data["current_period_end_date"]), transaction_id: data["last_transaction_id"], canceled_at: nil)
        when "subscription.canceled"
          raise Subscriptions::LifecycleError, "Invalid cancellation status" unless data["status"] == "canceled"

          Subscriptions::Change.new(**attributes, kind: :canceled, period_start: nil, period_end: nil,
                                    transaction_id: nil, canceled_at: parse_event_time(data["canceled_at"]))
        else
          raise Subscriptions::LifecycleError, "Unsupported subscription event"
        end
      end

      def create_hosted_checkout(customer_reference:, price_reference:, external_kind:, external_id:, request_id:, external_customer_id: nil)
        raise ArgumentError, "Creem requires a product mapping" unless external_kind == "product"

        payload = { product_id: external_id, request_id: request_id }
        payload[:customer_id] = external_customer_id unless external_customer_id.nil?
        data = @client.create_checkout(**payload)
        unless data.is_a?(Hash) && data["id"].is_a?(String) && !data["id"].strip.empty? &&
               data["mode"] == (mode == :production ? "prod" : "test") && data["status"] == "pending" && valid_checkout_url?(data["checkout_url"])
          raise Client::InvalidResponseError, "Creem returned an invalid hosted checkout"
        end

        if data.key?("request_id") && data["request_id"] != request_id
          raise Client::InvalidResponseError, "Creem checkout request ID mismatch"
        end
        if data.key?("product")
          returned_product = data["product"].is_a?(Hash) ? data["product"]["id"] : data["product"]
          unless returned_product == external_id
            raise Client::InvalidResponseError, "Creem checkout product mismatch"
          end
        end

        Checkout::HostedSession.new(
          id: data["id"], customer_reference: customer_reference, price_reference: price_reference,
          provider: provider_key, mode: mode, account_key: account_key, request_id: request_id, url: data["checkout_url"]
        )
      end

      private

      def parse_event_time(value)
        unless value.is_a?(String) && value.match?(/(?:Z|[+-]\d{2}:\d{2})\z/)
          raise Subscriptions::LifecycleError, "Invalid subscription timestamp"
        end
        Time.iso8601(value).utc
      rescue ArgumentError
        raise Subscriptions::LifecycleError, "Invalid subscription timestamp", cause: nil
      end

      def valid_checkout_url?(value)
        return false unless value.is_a?(String)

        uri = URI.parse(value)
        uri.is_a?(URI::HTTPS) && uri.host == "checkout.creem.io" && uri.port == 443 &&
          uri.userinfo.nil? && !uri.path.empty? && !uri.path.include?("\\")
      rescue URI::InvalidURIError
        false
      end
    end
  end
end
