module Messaging
  class Error < StandardError
    attr_reader :provider_payload

    def initialize(message = nil, provider_payload: nil)
      super(message)
      @provider_payload = provider_payload
    end
  end

  class AuthenticationError   < Error; end
  class InvalidRecipientError < Error; end
  class RateLimitedError      < Error; end
  class TransientError        < Error; end
  class PermanentError        < Error; end
  class ProviderError         < Error; end
  class UnknownProviderError  < Error; end
end
