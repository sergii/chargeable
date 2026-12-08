class PlaygroundController < ActionController::Base
  protect_from_forgery with: :exception
  before_action :authorize_sandbox

  def show
    if SandboxBilling.enabled?
      @attempts = Chargeable::Checkout::Attempt.where(**SandboxBilling.scope).order(id: :desc).limit(20)
      @subscriptions = Chargeable::Subscriptions::Subscription.where(**SandboxBilling.scope).order(id: :desc).limit(20)
      @receipts = Chargeable::Webhooks::Receipt.where(**SandboxBilling.scope).order(id: :desc).limit(20)
      @request_id = SecureRandom.uuid
    end
    render :show
  rescue ActiveRecord::ActiveRecordError
    render plain: "Sandbox database unavailable. Run the setup script.", status: :service_unavailable
  end

  def simulate
    @checkout = Chargeable.providers.fetch(:fake).new.create_checkout(
      customer_reference: "demo-account",
      price_reference: "pro-monthly"
    )
    if SandboxBilling.enabled?
      redirect_to root_path, status: :see_other
    else
      render :show
    end
  end

  def checkout
    return head :not_found unless SandboxBilling.enabled?

    request_id = params.require(:request_id)
    unless request_id.is_a?(String) && request_id.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/)
      return head :bad_request
    end

    result = SandboxBilling.checkout(request_id: request_id)
    redirect_to result.url, allow_other_host: true, status: :see_other
  rescue Chargeable::Error, ActiveRecord::ActiveRecordError
    render plain: "Checkout not confirmed. Inspect the local attempt before trying again.", status: :conflict
  end

  private

  def authorize_sandbox
    return unless SandboxBilling.enabled?

    password = SandboxBilling.configuration.fetch("PLAYGROUND_PASSWORD")
    authenticate_or_request_with_http_basic("Local sandbox") do |username, supplied|
      ActiveSupport::SecurityUtils.secure_compare(username.to_s, "playground") &
        ActiveSupport::SecurityUtils.secure_compare(supplied.to_s, password)
    end
  rescue Chargeable::Error
    render plain: "Sandbox configuration incomplete.", status: :service_unavailable
  end
end
