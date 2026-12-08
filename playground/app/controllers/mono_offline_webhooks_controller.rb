class MonoOfflineWebhooksController < ActionController::Metal
  def receive
    return reply(404) unless MonoOfflineBilling.enabled?
    return reply(413) if request.content_length.to_i > Chargeable::Mono::WebhookVerifier::MAX_BODY_BYTES

    adapter = MonoOfflineBilling.adapter
    receipt = Chargeable::Webhooks.receive(adapter: adapter, raw_body: request.raw_post,
      signature: request.get_header("HTTP_X_SIGN"))
    attempt = MonoOfflineBilling.attempts.find_by!(external_checkout_id: receipt.external_object_id)
    Chargeable::Payments.reconcile(attempt: attempt, adapter: adapter, receipt: receipt)
    reply(200)
  rescue Chargeable::Mono::WebhookVerifier::InvalidSignature
    reply(401)
  rescue Chargeable::Mono::WebhookVerifier::InvalidEvent
    reply(400)
  rescue Chargeable::Webhooks::ConflictingEventError, Chargeable::Payments::ReconciliationError
    reply(409)
  rescue Chargeable::Error, ActiveRecord::ActiveRecordError
    reply(503)
  end

  private

  def reply(code)
    self.status = code
    self.content_type = "text/plain"
    self.response_body = code == 200 ? "OK" : "Webhook not processed"
  end
end
