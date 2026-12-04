module Messaging
  module Providers
    module MetaInstagram
      # Parses the Instagram webhook format into the shared ParsedMessage struct
      # that ProcessInboundEvent understands:
      # { "object": "instagram", "entry": [{ "id": "<ig_account_id>", "messaging": [...] }] }
      #
      # account_phone_number_id carries the Instagram account ID (stored as
      # external_number_id on MessagingAccount); from_phone carries the sender's
      # Instagram-scoped ID (IGSID), which is the recipient id for replies.
      class WebhookParser
        ParsedMessage = Messaging::Providers::BaseWebhookParser::ParsedMessage
        ParsedUnknown = Messaging::Providers::BaseWebhookParser::ParsedUnknown

        ATTACHMENT_TYPES = {
          "image"     => "image",
          "video"     => "video",
          "audio"     => "audio",
          "file"      => "document",
          "ig_reel"   => "video",
          "reel"      => "video",
          "animated_image_share" => "image"
        }.freeze

        def self.call(payload)
          new(payload).call
        end

        def initialize(payload)
          @payload = payload
        end

        def call
          results = []

          Array(@payload["entry"]).each do |entry|
            ig_account_id = entry["id"].to_s

            Array(entry["messaging"]).each do |event|
              sender_id = event.dig("sender", "id")
              msg       = event["message"]
              next unless sender_id && msg
              next if msg["is_echo"] || msg["is_deleted"]

              results << parse_message(ig_account_id, sender_id.to_s, msg, event["timestamp"])
            end
          end

          results
        end

        private

        def parse_message(ig_account_id, sender_id, msg, timestamp_ms)
          type, body, raw = extract_content(msg)

          ParsedMessage.new(
            account_phone_number_id: ig_account_id,
            wamid:        msg["mid"],
            from_phone:   sender_id,
            type:         type,
            body:         body,
            timestamp:    Time.at(timestamp_ms.to_i / 1000.0).utc,
            contact_name: nil,
            raw_message:  raw
          )
        end

        # Returns [type, body, raw] where raw is shaped like the WhatsApp payload
        # ({ "<type>" => { ... } }) so ProcessInboundEvent can read captions/media.
        def extract_content(msg)
          return ["text", msg["text"], msg] if msg["text"].present?

          attachment = Array(msg["attachments"]).first
          type       = ATTACHMENT_TYPES[attachment&.dig("type")]
          return ["unsupported", nil, msg] unless type

          media = { "url" => attachment.dig("payload", "url"), "caption" => nil }
          [type, nil, msg.merge(type => media)]
        end
      end
    end
  end
end
