module Messaging
  module Providers
    module MetaMessenger
      # Parses the Messenger webhook format:
      # { "object": "page", "entry": [{ "id": "<page_id>", "messaging": [...] }] }
      class WebhookParser
        ParsedMessage = Data.define(:page_id, :sender_id, :type, :body, :timestamp, :raw_message)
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
            page_id = entry["id"]

            Array(entry["messaging"]).each do |event|
              sender_id = event.dig("sender", "id")
              next unless sender_id

              if (msg = event["message"])
                next if msg["is_echo"]
                results << parse_message(page_id, sender_id, msg, event["timestamp"])
              end
            end
          end

          results
        end

        private

        def parse_message(page_id, sender_id, msg, timestamp_ms)
          type = detect_type(msg)
          body = msg["text"]

          ParsedMessage.new(
            page_id:     page_id,
            sender_id:   sender_id,
            type:        type,
            body:        body,
            timestamp:   Time.at((timestamp_ms.to_i / 1000.0)).utc,
            raw_message: msg
          )
        end

        def detect_type(msg)
          return "text"     if msg["text"].present?
          return "image"    if msg.dig("attachments", 0, "type") == "image"
          return "video"    if msg.dig("attachments", 0, "type") == "video"
          return "audio"    if msg.dig("attachments", 0, "type") == "audio"
          return "document" if msg.dig("attachments", 0, "type") == "file"
          "unknown"
        end
      end
    end
  end
end
