module Messaging
  module Providers
    class BaseWebhookParser
      ParsedMessage = Data.define(:account_phone_number_id, :wamid, :from_phone, :type, :body, :timestamp, :contact_name, :raw_message)
      ParsedStatus  = Data.define(:account_phone_number_id, :wamid, :status, :timestamp, :error)
      ParsedUnknown = Data.define(:reason)

      def self.call(payload)
        new(payload).call
      end

      def initialize(payload)
        @payload = payload
      end

      def call
        results = []

        Array(@payload["entry"]).each do |entry|
          Array(entry["changes"]).each do |change|
            value = change["value"]
            next unless value.is_a?(Hash)

            phone_number_id = value.dig("metadata", "phone_number_id")
            next if phone_number_id.nil?

            contact_name_map = build_contact_name_map(value)

            Array(value["messages"]).each do |msg|
              results << parse_message(phone_number_id, msg, contact_name_map)
            end

            Array(value["statuses"]).each do |status|
              results << parse_status(phone_number_id, status)
            end
          end
        end

        results
      end

      private

      def build_contact_name_map(value)
        Array(value["contacts"]).each_with_object({}) do |contact, map|
          phone = contact["wa_id"]
          name  = contact.dig("profile", "name")
          map[phone] = name if phone && name
        end
      end

      def parse_message(phone_number_id, msg, contact_name_map)
        ParsedMessage.new(
          account_phone_number_id: phone_number_id,
          wamid:        msg["id"],
          from_phone:   msg["from"],
          type:         msg["type"] || "unknown",
          body:         msg.dig("text", "body"),
          timestamp:    Time.at(msg["timestamp"].to_i).utc,
          contact_name: contact_name_map[msg["from"]],
          raw_message:  msg
        )
      end

      def parse_status(phone_number_id, status)
        error = nil
        if (errors = status["errors"]) && errors.any?
          e = errors.first
          error = { code: e["code"], message: e["title"] || e["message"] }
        end

        ParsedStatus.new(
          account_phone_number_id: phone_number_id,
          wamid:     status["id"],
          status:    normalize_status_string(status["status"].to_s),
          timestamp: Time.at(status["timestamp"].to_i).utc,
          error:     error
        )
      end

      # Override in subclasses to remap provider-specific status strings.
      def normalize_status_string(raw_status)
        raw_status
      end
    end
  end
end
