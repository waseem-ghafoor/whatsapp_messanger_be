module Messaging
  module Providers
    module Telegram
      # Parses Telegram Update objects into the shared ParsedMessage/ParsedStatus
      # structs that ProcessInboundEvent understands.
      #
      # Telegram sends one update per POST. `account_phone_number_id` carries the
      # bot's numeric user_id (stored as external_number_id on MessagingAccount).
      class WebhookParser
        ParsedMessage = Messaging::Providers::BaseWebhookParser::ParsedMessage
        ParsedStatus  = Messaging::Providers::BaseWebhookParser::ParsedStatus
        ParsedUnknown = Messaging::Providers::BaseWebhookParser::ParsedUnknown

        def self.call(payload, bot_id:)
          new(payload, bot_id: bot_id).call
        end

        def initialize(payload, bot_id:)
          @payload = payload
          @bot_id  = bot_id.to_s
        end

        def call
          msg = @payload["message"] || @payload["channel_post"]
          return [ParsedUnknown.new(reason: "no message in update")] unless msg

          chat_id      = msg.dig("chat", "id").to_s
          from         = msg["from"] || {}
          contact_name = [from["first_name"], from["last_name"]].compact.join(" ").presence ||
                         from["username"].presence

          type, body, raw = extract_content(msg)

          [ParsedMessage.new(
            account_phone_number_id: @bot_id,
            wamid:        "tg_#{@payload['update_id']}",
            from_phone:   "tg:#{chat_id}",
            type:         type,
            body:         body,
            timestamp:    Time.at(msg["date"].to_i).utc,
            contact_name: contact_name,
            raw_message:  raw
          )]
        end

        private

        def extract_content(msg)
          if (text = msg["text"])
            ["text", text, { "text" => text }]
          elsif (photo = msg["photo"]&.last)
            ["image", msg["caption"].presence || "[photo]",
             { "image" => { "id" => photo["file_id"], "caption" => msg["caption"], "mime_type" => "image/jpeg", "file_size" => photo["file_size"] } }]
          elsif (doc = msg["document"])
            ["document", msg["caption"].presence || doc["file_name"].presence || "[document]",
             { "document" => { "id" => doc["file_id"], "caption" => msg["caption"], "mime_type" => doc["mime_type"], "file_size" => doc["file_size"], "filename" => doc["file_name"] } }]
          elsif (audio = msg["audio"] || msg["voice"])
            ["audio", msg["caption"].presence || "[audio]",
             { "audio" => { "id" => audio["file_id"], "mime_type" => audio["mime_type"], "file_size" => audio["file_size"] } }]
          elsif (video = msg["video"] || msg["video_note"])
            ["video", msg["caption"].presence || "[video]",
             { "video" => { "id" => video["file_id"], "mime_type" => video["mime_type"], "file_size" => video["file_size"] } }]
          else
            ["unsupported", "[unsupported message type]", msg]
          end
        end
      end
    end
  end
end
