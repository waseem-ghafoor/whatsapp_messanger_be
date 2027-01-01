module Messaging
  class EmbeddedSignup
    # Adds a brand-new phone number to a WABA the customer shared in the signup
    # popup, for when Meta's popup won't offer "Add a new number":
    #   1. create  - POST /{waba}/phone_numbers, then send the verification code
    #   2. verify  - POST /{phone}/verify_code with the code the customer got
    # EmbeddedSignup.call then registers the number and connects it.
    # All calls use the customer's own token, so Meta enforces what they may touch.
    class AddNumber
      CODE_METHODS = %w[SMS VOICE].freeze

      def self.create(access_token:, waba_id:, cc:, phone_number:, verified_name:, code_method: "SMS")
        cc           = cc.to_s.gsub(/\D/, "")
        phone_number = phone_number.to_s.gsub(/\D/, "")
        if waba_id.blank? || cc.blank? || phone_number.blank? || verified_name.blank?
          return invalid("Choose a WhatsApp Business Account and enter the country code, phone number and display name.")
        end

        body = Graph.post("/#{waba_id}/phone_numbers",
                          { cc: cc, phone_number: phone_number, verified_name: verified_name.to_s.strip }, access_token)
        phone_number_id = body["id"].to_s
        if phone_number_id.blank?
          return Messaging::Result.failure(code: "ADD_NUMBER_FAILED",
                                           message: Graph.error_message(body, "Meta could not add this phone number."))
        end

        sent = request_code(access_token: access_token, phone_number_id: phone_number_id, code_method: code_method)
        # The number exists on the WABA now; hand its id back either way so a
        # failed send can be retried with "Resend code".
        return Messaging::Result.failure(code: sent.code, message: sent.message, details: { phone_number_id: phone_number_id }) if sent.failure?

        Messaging::Result.success({ phone_number_id: phone_number_id })
      rescue StandardError => e
        network_failure(e)
      end

      def self.request_code(access_token:, phone_number_id:, code_method: "SMS")
        method = CODE_METHODS.include?(code_method.to_s.upcase) ? code_method.to_s.upcase : "SMS"
        body = Graph.post("/#{phone_number_id}/request_code", { code_method: method, language: "en_US" }, access_token)
        return Messaging::Result.success({ phone_number_id: phone_number_id }) if body["success"]

        Messaging::Result.failure(code: "CODE_REQUEST_FAILED",
                                  message: Graph.error_message(body, "Meta could not send the verification code."))
      rescue StandardError => e
        network_failure(e)
      end

      def self.verify(access_token:, phone_number_id:, code:)
        code = code.to_s.gsub(/\D/, "")
        return invalid("Enter the verification code you received.") if code.blank?

        body = Graph.post("/#{phone_number_id}/verify_code", { code: code }, access_token)
        return Messaging::Result.success({ phone_number_id: phone_number_id }) if body["success"]

        Messaging::Result.failure(code: "CODE_INVALID",
                                  message: Graph.error_message(body, "That code didn't work. Check it and try again."))
      rescue StandardError => e
        network_failure(e)
      end

      def self.invalid(message)
        Messaging::Result.failure(code: "INVALID_INPUT", message: message)
      end

      def self.network_failure(error)
        Rails.logger.warn("[EmbeddedSignup] add number raised #{error.class}: #{error.message}")
        Messaging::Result.failure(code: "META_UNREACHABLE", message: "Could not reach Meta. Please try again.")
      end

      private_class_method :invalid, :network_failure
    end
  end
end
