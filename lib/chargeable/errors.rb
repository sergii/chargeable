module Chargeable
  class Error < StandardError; end
  class UnknownProviderError < Error; end
  class DuplicateProviderError < Error; end
  class UnsupportedCapabilityError < Error; end
end
