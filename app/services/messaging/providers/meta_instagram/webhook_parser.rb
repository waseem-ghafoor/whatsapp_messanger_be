module Messaging
  module Providers
    module MetaInstagram
      # Parses the Instagram webhook format:
      # { "object": "instagram", "entry": [{ "id": "<ig_account_id>", "messaging": [...] }] }
      class WebhookParser
        ParsedMessage = Data.define(:instagram_account_id, :sender_id, :type, :body, :timestamp, :raw_message)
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
            ig_account_id = entry["id"]

            Array(entry["messaging"]).each do |event|
              sender_id = event.dig("sender", "id")
              next unless sender_id

              if (msg = event["message"])
                next if msg["is_echo"]
                results << parse_message(ig_account_id, sender_id, msg, event["timestamp"])
              end
            end
          end

          results
        end

        private

        def parse_message(ig_account_id, sender_id, msg, timestamp_ms)
          type = detect_type(msg)
          body = msg["text"]

          ParsedMessage.new(
            instagram_account_id: ig_account_id,
            sender_id:            sender_id,
            type:                 type,
            body:                 body,
            timestamp:            Time.at((timestamp_ms.to_i / 1000.0)).utc,
            raw_message:          msg
          )
        end

        def detect_type(msg)
          return "text"  if msg["text"].present?
          attachment_type = msg.dig("attachments", 0, "type")
          return "image" if attachment_type == "image"
          return "video" if attachment_type == "video"
          return "audio" if attachment_type == "audio"
          "unknown"
        end
      end
    end
  end
end
