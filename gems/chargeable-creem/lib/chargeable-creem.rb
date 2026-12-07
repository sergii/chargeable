require "chargeable"
require "chargeable/creem/version"
require "chargeable/creem/adapter"
require "chargeable/creem/client"
require "chargeable/creem/webhook_verifier"

Chargeable.providers.register(:creem, Chargeable::Creem::Adapter)
