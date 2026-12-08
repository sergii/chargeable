require "openssl"
require "base64"
require "digest"
require "json"
require "time"

module Chargeable
  module Mono
    class WebhookVerifier
      class InvalidSignature < Chargeable::Error; end
      class InvalidEvent < Chargeable::Error; end

      MAX_BODY_BYTES = 256 * 1024
      MAX_AMOUNT = 2**63 - 1

      def initialize(public_key:)
        unless public_key.is_a?(String) && public_key.bytesize.between?(1, 4096)
          raise ArgumentError, "Invalid Mono public key"
        end
        pem = Base64.strict_decode64(public_key)
        unless pem.start_with?("-----BEGIN PUBLIC KEY-----") && pem.strip.end_with?("-----END PUBLIC KEY-----")
          raise ArgumentError, "Invalid Mono public key"
        end
        @key = OpenSSL::PKey.read(pem)
        unless @key.is_a?(OpenSSL::PKey::EC) && @key.public? && !@key.private? && @key.group.curve_name == "prime256v1"
          raise ArgumentError, "Expected a P-256 public key"
        end
        @key.check_key
      rescue OpenSSL::OpenSSLError, ArgumentError
        raise ArgumentError, "Invalid Mono public key", cause: nil
      end

      def verify(raw_body:, signature:)
        unless raw_body.is_a?(String) && raw_body.bytesize.between?(1, MAX_BODY_BYTES) &&
               signature.is_a?(String) && signature.bytesize.between?(1, 128)
          raise InvalidSignature, "Invalid Mono signature or body"
        end
        begin
          der = Base64.strict_decode64(signature)
          valid = @key.verify("SHA256", der, raw_body)
        rescue ArgumentError, OpenSSL::OpenSSLError
          valid = false
        end
        raise InvalidSignature, "Invalid Mono signature" unless valid

        data = JSON.parse(raw_body)
        unless data.is_a?(Hash) && identifier?(data["invoiceId"]) &&
               data["status"].is_a?(String) && data["status"].match?(/\A[a-z_]{1,64}\z/) &&
               amount?(data["amount"]) && data["ccy"].is_a?(Integer) && data["ccy"].between?(1, 999)
          raise InvalidEvent, "Invalid Mono invoice status"
        end
        modified_at = timestamp(data["modifiedDate"])
        if data.key?("createdDate") && timestamp(data["createdDate"]) > modified_at
          raise InvalidEvent, "Invalid Mono invoice timestamps"
        end
        if data.key?("reference") && !data["reference"].nil? && !identifier?(data["reference"])
          raise InvalidEvent, "Invalid Mono invoice reference"
        end
        if data.key?("finalAmount") && !data["finalAmount"].nil? && !amount?(data["finalAmount"])
          raise InvalidEvent, "Invalid Mono final amount"
        end

        # The API provides an invoice revision rather than a provider event ID.
        # Conflicting bodies at the same revision require reconciliation.
        revision = Digest::SHA256.hexdigest(JSON.generate([data["invoiceId"], modified_at.iso8601(3)]))
        normalized = data.slice("status", "amount", "ccy", "finalAmount", "reference")
        normalized["cancellation_present"] = true if !data["cancelList"].nil? && data["cancelList"] != []
        Chargeable::Webhooks::Event.new(
          id: "invoice_#{revision}", type: "invoice.status", external_object_id: data["invoiceId"],
          occurred_at: modified_at, data: normalized, digest: Digest::SHA256.hexdigest(raw_body)
        )
      rescue JSON::ParserError, EncodingError
        raise InvalidEvent, "Invalid Mono webhook JSON", cause: nil
      end

      private

      def identifier?(value)
        value.is_a?(String) && value.match?(/\A[a-zA-Z0-9_-]{1,128}\z/)
      end

      def amount?(value)
        value.is_a?(Integer) && value.between?(0, MAX_AMOUNT)
      end

      def timestamp(value)
        unless value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?(?:Z|[+-]\d{2}:\d{2})\z/)
          raise InvalidEvent, "Invalid Mono invoice timestamp"
        end
        parsed = Time.iso8601(value).utc
        raise InvalidEvent, "Invalid Mono invoice timestamp" unless parsed.year.between?(1970, 9999)
        parsed
      rescue ArgumentError
        raise InvalidEvent, "Invalid Mono invoice timestamp", cause: nil
      end
    end
  end
end
