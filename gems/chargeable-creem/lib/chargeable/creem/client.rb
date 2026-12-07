require "net/http"
require "json"
require "uri"
require "openssl"

module Chargeable
  module Creem
    class Client
      HOSTS = {
        test: "https://test-api.creem.io",
        production: "https://api.creem.io"
      }.freeze

      class Error < Chargeable::Error; end
      class TransportError < Error; end
      class InvalidResponseError < Error; end

      class ResponseError < Error
        attr_reader :status

        def initialize(status)
          @status = status
          super("Creem API returned HTTP #{status}")
        end
      end

      attr_reader :mode

      def initialize(api_key:, mode: :test, http_factory: Net::HTTP)
        @base_url = HOSTS.fetch(mode) { raise ArgumentError, "Unknown Creem mode" }
        unless api_key.is_a?(String) && !api_key.strip.empty? && !api_key.match?(/[\r\n]/)
          raise ArgumentError, "A valid Creem API key is required"
        end

        @mode = mode
        @api_key = api_key.dup.freeze
        @http_factory = http_factory
      end

      def inspect
        "#<#{self.class} endpoint=#{@base_url}>"
      end

      def create_checkout(product_id:, request_id: nil, customer_id: nil)
        unless product_id.is_a?(String) && !product_id.strip.empty?
          raise ArgumentError, "Product ID is required"
        end
        if request_id && (!request_id.is_a?(String) || request_id.strip.empty?)
          raise ArgumentError, "Request ID must be a non-empty string"
        end

        if !customer_id.nil? && (!customer_id.is_a?(String) || customer_id.strip.empty?)
          raise ArgumentError, "Customer ID must be a non-empty string"
        end

        payload = { product_id: product_id }
        payload[:customer] = { id: customer_id } unless customer_id.nil?
        payload[:request_id] = request_id if request_id
        post("/v1/checkouts", payload)
      end

      private

      def post(path, payload)
        uri = URI("#{@base_url}#{path}")
        request = Net::HTTP::Post.new(uri)
        request["x-api-key"] = @api_key
        request["Content-Type"] = "application/json"
        request["Accept"] = "application/json"
        request.body = JSON.generate(payload)

        http = @http_factory.new(uri.host, uri.port)
        http.use_ssl = true
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.open_timeout = 5
        http.read_timeout = 15
        http.write_timeout = 15
        # Never automatically repeat a checkout creation.
        http.max_retries = 0
        response = http.start { |connection| connection.request(request) }
        status = response.code.to_i
        raise ResponseError, status unless (200..299).cover?(status)

        data = JSON.parse(response.body.to_s)
        raise InvalidResponseError, "Creem API returned a non-object response" unless data.is_a?(Hash)

        data
      rescue JSON::ParserError
        raise InvalidResponseError, "Creem API returned invalid JSON", cause: nil
      rescue Timeout::Error, IOError, SystemCallError, SocketError, OpenSSL::SSL::SSLError
        raise TransportError, "Creem API request failed", cause: nil
      end
    end
  end
end
