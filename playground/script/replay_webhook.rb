abort "Sandbox is disabled" unless SandboxBilling.enabled?
event_id = ENV.fetch("CREEM_EVENT_ID")
receipt = Chargeable::Webhooks::Receipt.find_by!(**SandboxBilling.scope, external_id: event_id)
SandboxBilling.process(receipt: receipt)
puts "Receipt processed: #{receipt.external_id}"
