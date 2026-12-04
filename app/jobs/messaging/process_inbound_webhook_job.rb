module Messaging
  class ProcessInboundWebhookJob < ApplicationJob
    queue_as :messaging

    def perform(event_id)
      event = ProviderWebhookEvent.find(event_id)
      return unless event.pending?

      parser = resolve_parser(event.provider)
      unless parser || event.provider == "telegram_bot"
        event.update!(status: :ignored, error_message: "No parser for provider: #{event.provider}")
        return
      end

      parsed_items = parse_items(event, parser)

      if parsed_items.empty?
        event.update!(status: :ignored, error_message: "No parseable items in payload")
        return
      end

      parsed_items.each do |item|
        Messaging::ProcessInboundEvent.call(event, item)
      end
    rescue StandardError => e
      event&.update!(status: :failed, error_message: e.message.truncate(500))
      raise
    end

    private

    def resolve_parser(provider)
      case provider
      when "meta_whatsapp"
        Messaging::Providers::MetaWhatsapp::WebhookParser
      when "three_sixty_dialog"
        Messaging::Providers::ThreeSixtyDialog::WebhookParser
      when "meta_messenger"
        Messaging::Providers::MetaMessenger::WebhookParser
      when "meta_instagram"
        Messaging::Providers::MetaInstagram::WebhookParser
      end
    end

    def parse_items(event, parser)
      if event.provider == "telegram_bot"
        bot_id = event.messaging_account&.external_number_id
        return [] unless bot_id.present?

        Messaging::Providers::Telegram::WebhookParser.call(event.payload, bot_id: bot_id)
      else
        parser.call(event.payload)
      end
    end
  end
end
