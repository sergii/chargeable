require "net/http"
require "json"
require "uri"
require "openssl"
require "time"

module Chargeable
  module Mono
    class Client
      BASE_URL = "https://api.monobank.ua".freeze
      CURRENCIES = { "UAH" => 980 }.freeze

      class Error < Chargeable::Error; end
      class TransportError < Error; end
      class InvalidResponseError < Error; end

      class ResponseError < Error
        attr_reader :status

        def initialize(status)
          @status = status
          super("Mono API returned HTTP #{status}")
        end
      end

      attr_reader :mode

      # Mono uses the same endpoint for test and live tokens. The caller must supply a test token.
      def initialize(token:, mode:, webhook_url: nil, http_factory: Net::HTTP)
        raise ArgumentError, "Only test-mode integration is supported" unless mode == :test
        unless token.is_a?(String) && !token.strip.empty? && !token.match?(/[\r\n]/)
          raise ArgumentError, "A valid Mono test token is required"
        end

        if webhook_url
          begin
            uri = URI.parse(webhook_url)
            unless uri.is_a?(URI::HTTPS) && uri.host && !uri.host.empty? && uri.userinfo.nil? && uri.fragment.nil?
              raise ArgumentError, "Webhook URL must be HTTPS without credentials or fragment"
            end
          rescue URI::InvalidURIError, TypeError
            raise ArgumentError, "Invalid webhook URL", cause: nil
          end
        end
        @webhook_url = webhook_url&.dup&.freeze
        @mode = mode
        @token = token.dup.freeze
        @http_factory = http_factory
      end

      def inspect
        "#<#{self.class} mode=#{mode}>"
      end

      def create_invoice(amount_minor:, currency:, reference:)
        unless amount_minor.is_a?(Integer) && amount_minor.between?(1, 2**63 - 1)
          raise ArgumentError, "A positive integer amount is required"
        end
        ccy = CURRENCIES.fetch(currency) { raise ArgumentError, "Unsupported currency" }
        validate_identifier!(reference)
        payload = { amount: amount_minor, ccy: ccy, merchantPaymInfo: { reference: reference }, paymentType: "debit" }
        payload[:webHookUrl] = @webhook_url if @webhook_url
        request_json(Net::HTTP::Post, "/api/merchant/invoice/create", payload: payload)
      end

      def create_subscription(amount_minor:, currency:, billing_interval:, interval_count:)
        unless amount_minor.is_a?(Integer) && amount_minor.between?(1, 2**63 - 1)
          raise ArgumentError, "A positive integer amount is required"
        end
        ccy = CURRENCIES.fetch(currency) { raise ArgumentError, "Unsupported currency" }
        unit = { "day" => "d", "week" => "w", "month" => "m", "year" => "y" }.fetch(billing_interval) do
          raise ArgumentError, "Unsupported billing interval"
        end
        unless interval_count.is_a?(Integer) && interval_count.positive?
          raise ArgumentError, "A positive interval count is required"
        end
        # The subscription create API has no documented merchant reference or idempotency key.
        # Do not attach invoice webhook callbacks to subscription events.
        request_json(Net::HTTP::Post, "/api/merchant/subscription/create", payload: {
          amount: amount_minor, ccy: ccy, interval: "#{interval_count}#{unit}"
        })
      end

      def subscription_status(subscription_id:)
        validate_identifier!(subscription_id)
        request_json(Net::HTTP::Get, "/api/merchant/subscription/status", query: { subscriptionId: subscription_id })
      end

      def subscription_payments(subscription_id:, date_from:, date_to: nil, page: 1, limit: 20)
        validate_identifier!(subscription_id)
        unless date_from.is_a?(Time) && (date_to.nil? || (date_to.is_a?(Time) && date_to >= date_from)) &&
               page.is_a?(Integer) && page.between?(1, 1_000_000) && limit.is_a?(Integer) && limit.between?(1, 100)
          raise ArgumentError, "Invalid subscription history range or pagination"
        end
        query = { subscriptionId: subscription_id, dateFrom: date_from.iso8601(3), page: page, limit: limit }
        query[:dateTo] = date_to.iso8601(3) if date_to
        request_json(Net::HTTP::Get, "/api/merchant/subscription/payments", query: query)
      end

      def cancel_subscription(subscription_id:)
        validate_identifier!(subscription_id)
        request_json(Net::HTTP::Post, "/api/merchant/subscription/edit",
          payload: { subscriptionId: subscription_id, action: "cancel" }, empty_success: true)
      end

      def invoice_status(invoice_id:)
        validate_identifier!(invoice_id)
        request_json(Net::HTTP::Get, "/api/merchant/invoice/status", query: { invoiceId: invoice_id })
      end

      def webhook_public_key
        data = request_json(Net::HTTP::Get, "/api/merchant/pubkey")
        key = data["key"]
        unless key.is_a?(String) && key.bytesize.between?(1, 4096)
          raise InvalidResponseError, "Mono returned an invalid public key"
        end
        key
      end

      private

      def validate_identifier!(value)
        unless value.is_a?(String) && value.match?(/\A[a-zA-Z0-9_-]{1,128}\z/)
          raise ArgumentError, "Invalid invoice identifier or reference"
        end
      end

      def request_json(method, path, payload: nil, query: nil, empty_success: false)
        uri = URI("#{BASE_URL}#{path}")
        uri.query = URI.encode_www_form(query) if query
        request = method.new(uri)
        request["X-Token"] = @token
        request["Accept"] = "application/json"
        if payload
          request["Content-Type"] = "application/json"
          request.body = JSON.generate(payload)
        end

        http = @http_factory.new(uri.host, uri.port)
        http.use_ssl = true
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.open_timeout = 5
        http.read_timeout = 15
        http.write_timeout = 15
        # Do not repeat an invoice creation after an ambiguous transport failure.
        http.max_retries = 0
        response = http.start { |connection| connection.request(request) }
        status = response.code.to_i
        raise ResponseError, status unless (200..299).cover?(status)

        if empty_success
          unless status == 200 && (response.body.to_s.strip.empty? || response.body.to_s.strip == "{}")
            raise InvalidResponseError, "Unexpected Mono cancellation response"
          end
          return true
        end
        data = JSON.parse(response.body.to_s)
        raise InvalidResponseError, "Mono returned a non-object response" unless data.is_a?(Hash)

        data
      rescue JSON::ParserError
        raise InvalidResponseError, "Mono returned invalid JSON", cause: nil
      rescue Timeout::Error, IOError, SystemCallError, SocketError, OpenSSL::SSL::SSLError
        raise TransportError, "Mono API request failed", cause: nil
      end
    end
  end
end
