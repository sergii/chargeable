require "chargeable"
require "chargeable/creem/version"
require "chargeable/creem/adapter"

Chargeable.providers.register(:creem, Chargeable::Creem::Adapter)
