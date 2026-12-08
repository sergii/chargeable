require "time"

module Chargeable
  module Mono
    module ScheduleSnapshot
      def self.normalize(data)
        unless data.is_a?(Hash) && data["subscriptionId"].is_a?(String) &&
               data["subscriptionId"].match?(/\A[a-zA-Z0-9_-]{1,128}\z/) &&
               data["status"].is_a?(String) && data["status"].match?(/\A[a-z_]{1,64}\z/) &&
               data["amount"].is_a?(Integer) && data["amount"].between?(1, 2**63 - 1) &&
               data["ccy"].is_a?(Integer) && data["ccy"] == 980 &&
               data["interval"].is_a?(String)
          raise Subscriptions::LifecycleError, "Invalid Mono subscription schedule"
        end
        interval = /\A([1-9][0-9]{0,9})([dwmy])\z/.match(data["interval"])
        raise Subscriptions::LifecycleError, "Invalid Mono interval" unless interval

        summary = data["summary"]
        valid_summary = summary.is_a?(Hash) && %w[totalPaid totalFailed].all? { |field| summary[field].nil? || (summary[field].is_a?(Integer) && summary[field] >= 0) }
        unless summary.nil? || valid_summary
          raise Subscriptions::LifecycleError, "Invalid Mono subscription summary"
        end

        next_charge_at = data["nextChargeDate"]
        unless next_charge_at.nil?
          unless next_charge_at.is_a?(String) && next_charge_at.match?(/(?:Z|[+-]\d{2}:\d{2})\z/)
            raise Subscriptions::LifecycleError, "Invalid Mono charge date"
          end
          next_charge_at = Time.iso8601(next_charge_at).utc
        end

        Subscriptions::Schedule.new(external_id: data["subscriptionId"], provider_status: data["status"],
          amount_minor: data["amount"], currency: "UAH",
          billing_interval: { "d" => "day", "w" => "week", "m" => "month", "y" => "year" }.fetch(interval[2]),
          interval_count: interval[1].to_i, next_charge_at: next_charge_at,
          total_paid: summary&.fetch("totalPaid", nil), total_failed: summary&.fetch("totalFailed", nil))
      rescue ArgumentError
        raise Subscriptions::LifecycleError, "Invalid Mono subscription schedule", cause: nil
      end
    end
  end
end
