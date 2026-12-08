class SandboxWebhooksController < ActionController::Metal
  def receive
    return reply(503) unless SandboxBilling.enabled?
    return reply(413) if request.content_length.to_i > Chargeable::Creem::WebhookVerifier::MAX_BODY_BYTES

    adapter = SandboxBilling.adapter
    receipt = Chargeable::Webhooks.receive(
      adapter: adapter, raw_body: request.raw_post, signature: request.get_header("HTTP_CREEM_SIGNATURE")
    )
    SandboxBilling.process(receipt: receipt, using: adapter)
    reply(200)
  rescue Chargeable::Creem::WebhookVerifier::InvalidSignature
    reply(401)
  rescue Chargeable::Creem::WebhookVerifier::InvalidEvent
    reply(400)
  rescue Chargeable::Webhooks::ConflictingEventError, Chargeable::Checkout::CorrelationError, Chargeable::Subscriptions::LifecycleError
    reply(409)
  rescue ActiveRecord::RecordNotFound, ActiveRecord::ActiveRecordError, Chargeable::Error
    reply(503)
  end

  private

  def reply(code)
    self.status = code
    self.content_type = "text/plain"
    self.response_body = code == 200 ? "OK" : "Webhook not processed"
  end
end
