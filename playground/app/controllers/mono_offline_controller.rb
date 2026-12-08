class MonoOfflineController < ActionController::Base
  protect_from_forgery with: :exception
  before_action :authorize_offline
  rescue_from Chargeable::Error, ActiveRecord::ActiveRecordError, ArgumentError do
    render plain: "Offline scenario rejected", status: :conflict
  end

  def show
    @attempts = MonoOfflineBilling.attempts.includes(:payment, :subscription_cancellation).order(:id)
    @receipts = MonoOfflineBilling.receipts.count
    @request_ids = { "once" => SecureRandom.uuid, "monthly" => SecureRandom.uuid }
    render :show
  end

  def checkout
    kind = params.require(:kind)
    request_id = params.require(:request_id)
    unless MonoOfflineBilling::PRICES.key?(kind) && request_id.is_a?(String) && request_id.match?(/\A[0-9a-f-]{36}\z/)
      return head :bad_request
    end
    session = MonoOfflineBilling.checkout(kind: kind, request_id: request_id)
    redirect_to session.url, allow_other_host: true, status: :see_other
  end

  def schedule
    attempt = MonoOfflineBilling.attempts.find_by!(external_checkout_id: "s2_test")
    schedule = Chargeable::Subscriptions.read_schedule(attempt: attempt, adapter: MonoOfflineBilling.adapter)
    render json: { schedule: schedule.to_h, paid_periods: Chargeable::Subscriptions::Subscription.where(provider: "mono").count }
  end

  def history
    attempt = MonoOfflineBilling.attempts.find_by!(external_checkout_id: "s2_test")
    page = Chargeable::Subscriptions.read_charges(attempt: attempt, adapter: MonoOfflineBilling.adapter,
      date_from: Time.utc(2026, 12, 1), date_to: Time.utc(2027, 2, 1), page: Integer(params.fetch(:page, "1")), limit: 1)
    render json: { observations: page.observations.map(&:to_h), current_page: page.current_page,
      total_items: page.total_items, total_pages: page.total_pages }
  end

  def cancel
    attempt = MonoOfflineBilling.attempts.find_by!(external_checkout_id: "s2_test")
    Chargeable::Subscriptions.cancel_schedule(attempt: attempt, adapter: MonoOfflineBilling.adapter)
    redirect_to "/__mono", status: :see_other
  end

  private

  def authorize_offline
    return head :not_found unless MonoOfflineBilling.enabled?
    authenticate_or_request_with_http_basic("Offline acceptance") do |username, password|
      ActiveSupport::SecurityUtils.secure_compare(username.to_s, "playground") &
        ActiveSupport::SecurityUtils.secure_compare(password.to_s, ENV.fetch("PLAYGROUND_PASSWORD"))
    end
  end
end
