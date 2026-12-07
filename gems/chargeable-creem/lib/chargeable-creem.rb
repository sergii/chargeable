require "chargeable"
require "chargeable/creem/version"
require "chargeable/creem/adapter"
require "chargeable/creem/client"

Chargeable.providers.register(:creem, Chargeable::Creem::Adapter)
