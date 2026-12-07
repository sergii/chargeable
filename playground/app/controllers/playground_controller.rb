class PlaygroundController < ActionController::Base
  protect_from_forgery with: :exception

  def show
    render :show
  end

  def simulate
    @checkout = Chargeable.providers.fetch(:fake).new.create_checkout(
      customer_reference: "demo-account",
      price_reference: "pro-monthly"
    )
    render :show
  end
end
