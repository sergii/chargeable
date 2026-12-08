require "openssl"
require "json"
require "digest"
require "time"

module Chargeable
  module Creem
    class WebhookVerifier
      class InvalidSignature < Chargeable::Error; end
      class InvalidEvent < Chargeable::Error; end

      MAX_BODY_BYTES = 256 * 1024
      OBJECT_FIELDS = %w[status mode request_id current_period_start_date current_period_end_date canceled_at last_transaction_id].freeze
      RELATION_FIELDS = %w[customer product subscription order transaction].freeze

      def initialize(secret:, mode:)
        raise ArgumentError, "Webhook secret is required" unless secret.is_a?(String) && !secret.strip.empty?
        raise ArgumentError, "Invalid mode" unless %i[test production].include?(mode)

        @secret = secret.dup.freeze
        @mode = mode
      end

      def inspect
        "#<#{self.class} mode=#{@mode}>"
      end

      def verify(raw_body:, signature:)
        unless raw_body.is_a?(String) && raw_body.bytesize <= MAX_BODY_BYTES && signature.is_a?(String) && signature.match?(/\A[0-9a-fA-F]{64}\z/)
          raise InvalidSignature, "Invalid webhook signature or body"
        end

        expected = OpenSSL::HMAC.digest("SHA256", @secret, raw_body)
        actual = [signature].pack("H*")
        raise InvalidSignature, "Invalid webhook signature" unless OpenSSL.fixed_length_secure_compare(expected, actual)

        envelope = JSON.parse(raw_body)
        object = envelope.is_a?(Hash) ? envelope["object"] : nil
        unless object.is_a?(Hash) && identifier?(envelope["id"]) && identifier?(envelope["eventType"]) &&
               identifier?(object["id"]) && envelope["created_at"].is_a?(Integer) &&
               envelope["created_at"].between?(0, 253402300799999)
          raise InvalidEvent, "Invalid webhook envelope"
        end

        # Some documented events omit mode; the configured endpoint secret defines the scope.
        if object.key?("mode") && object["mode"] != (@mode == :production ? "prod" : "test")
          raise InvalidEvent, "Webhook mode mismatch"
        end

        data = object.slice(*OBJECT_FIELDS).select { |_key, value| value.nil? || identifier?(value) }
        RELATION_FIELDS.each do |field|
          value = object[field]
          id = value.is_a?(Hash) ? value["id"] : value
          data["#{field}_id"] = id if identifier?(id)
        end
        subscription = object["subscription"]
        if subscription.is_a?(Hash)
          if subscription.key?("mode") && subscription["mode"] != (@mode == :production ? "prod" : "test")
            raise InvalidEvent, "Nested subscription mode mismatch"
          end
          nested = subscription.slice("id", "status").select { |_key, value| identifier?(value) }
          %w[customer product].each do |field|
            value = subscription[field]
            id = value.is_a?(Hash) ? value["id"] : value
            nested[field] = id if identifier?(id)
          end
          data["subscription"] = nested
        end
        order = object["order"]
        if order.is_a?(Hash)
          data["order"] = order.slice("id", "customer", "product", "amount", "currency", "status", "type").select do |_key, value|
            identifier?(value) || value.is_a?(Integer)
          end
        end

        Chargeable::Webhooks::Event.new(
          id: envelope["id"], type: envelope["eventType"], external_object_id: object["id"],
          occurred_at: Time.at(Rational(envelope["created_at"], 1000)).utc,
          data: data, digest: Digest::SHA256.hexdigest(raw_body)
        )
      rescue JSON::ParserError, EncodingError
        raise InvalidEvent, "Invalid webhook JSON", cause: nil
      end

      private

      def identifier?(value)
        value.is_a?(String) && !value.strip.empty? && value.bytesize <= 255
      end
    end
  end
end
