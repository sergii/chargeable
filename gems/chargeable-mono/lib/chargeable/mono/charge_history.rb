require "time"

module Chargeable
  module Mono
    module ChargeHistory
      # Provisional wire shape from a community SDK; live acceptance is mandatory.
      def self.normalize(data, page:, limit:, date_from:, date_to:)
        invalid = -> { raise Subscriptions::LifecycleError, "Invalid Mono charge history" }
        invalid.call unless data.is_a?(Hash) && data["payments"].is_a?(Array) && data["pagination"].is_a?(Hash)
        pagination = data.fetch("pagination")
        fields = %w[currentPage totalPages totalItems itemsPerPage]
        invalid.call unless fields.all? { |field| pagination[field].is_a?(Integer) && pagination[field] >= 0 }
        invalid.call unless pagination["currentPage"] == page && pagination["itemsPerPage"].between?(1, limit) &&
          data["payments"].length <= pagination["itemsPerPage"] && data["payments"].length <= pagination["totalItems"]
        observations = data["payments"].map do |charge|
          invalid.call unless charge.is_a?(Hash) && charge["amount"].is_a?(Integer) &&
            charge["amount"].between?(1, 2**63 - 1) && charge["ccy"].is_a?(Integer) && charge["ccy"] == 980 &&
            %w[new success failed].include?(charge["status"]) &&
            charge["chargedAt"].is_a?(String) && charge["chargedAt"].match?(/(?:Z|[+-]\d{2}:\d{2})\z/)
          timestamp = Time.iso8601(charge["chargedAt"]).utc
          invalid.call if timestamp < date_from || (date_to && timestamp > date_to)
          Subscriptions::ChargeObservation.new(charged_at: timestamp, amount_minor: charge["amount"],
            currency: "UAH", provider_status: charge["status"])
        end
        # Do not merge potentially distinct charges that share a timestamp.
        invalid.call unless observations.map(&:charged_at).uniq.length == observations.length
        Subscriptions::ChargePage.new(observations: observations.freeze, current_page: pagination["currentPage"],
          total_pages: pagination["totalPages"], total_items: pagination["totalItems"], items_per_page: pagination["itemsPerPage"])
      rescue ArgumentError
        raise Subscriptions::LifecycleError, "Invalid Mono charge history", cause: nil
      end
    end
  end
end
