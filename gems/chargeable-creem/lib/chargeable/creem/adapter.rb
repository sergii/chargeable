require "uri"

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
        (@webhook_verifier ? [:hosted_checkout, :webhook_verification, :checkout_correlation] : [:hosted_checkout]).freeze
      end

      def verify_webhook(raw_body:, signature:)
        return super unless @webhook_verifier

        @webhook_verifier.verify(raw_body: raw_body, signature: signature)
      end

      def checkout_completion(receipt:)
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

      def create_hosted_checkout(customer_reference:, price_reference:, external_kind:, external_id:, request_id:, external_customer_id: nil)
        raise ArgumentError, "Creem requires a product mapping" unless external_kind == "product"

        payload = { product_id: external_id, request_id: request_id }
        payload[:customer_id] = external_customer_id unless external_customer_id.nil?
        data = @client.create_checkout(**payload)
        unless data.is_a?(Hash) && data["id"].is_a?(String) && !data["id"].strip.empty? &&
               data["mode"] == mode.to_s && data["status"] == "pending" && valid_checkout_url?(data["checkout_url"])
          raise Client::InvalidResponseError, "Creem returned an invalid hosted checkout"
        end

        Checkout::HostedSession.new(
          id: data["id"], customer_reference: customer_reference, price_reference: price_reference,
          provider: provider_key, mode: mode, account_key: account_key, request_id: request_id, url: data["checkout_url"]
        )
      end

      private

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
