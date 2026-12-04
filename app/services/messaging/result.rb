module Messaging
  class Result
    attr_reader :data, :code, :message, :details

    def self.success(data = nil)
      new(success: true, data: data)
    end

    def self.failure(code:, message:, details: {})
      new(success: false, code: code, message: message, details: details)
    end

    def success?
      @success
    end

    def failure?
      !@success
    end

    private

    def initialize(success:, data: nil, code: nil, message: nil, details: {})
      @success = success
      @data    = data
      @code    = code
      @message = message
      @details = details
    end
  end
end
