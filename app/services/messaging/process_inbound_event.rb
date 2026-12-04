module Messaging
  # Processes one parsed item from a provider webhook event.
  # Idempotent: duplicate deliveries of the same wamid produce no extra records.
  class ProcessInboundEvent
    def self.call(event, parsed_item)
      new(event, parsed_item).call
    end

    def initialize(event, parsed_item)
      @event = event
      @parsed = parsed_item
    end

    def call
      case @parsed
      when Providers::BaseWebhookParser::ParsedMessage
        process_message
      when Providers::BaseWebhookParser::ParsedStatus
        process_status
      else
        @event.update!(status: :ignored, error_message: "Unknown parsed item type: #{@parsed.class}")
      end
    end

    private

    def process_message
      account = resolve_account(@parsed.account_phone_number_id)
      return ignore_event("unknown phone_number_id: #{@parsed.account_phone_number_id}") unless account

      @event.update!(messaging_account: account)

      conversation = Conversation.find_or_create_by!(
        messaging_account: account,
        contact_phone_number: @parsed.from_phone
      )

      resolved_type = supported_type(@parsed.type)
      is_new        = false

      message = nil
      begin
        message = conversation.messages.find_or_create_by!(
          provider:    account.provider,
          external_id: @parsed.wamid
        ) do |m|
          m.messaging_account  = account
          m.direction          = :inbound
          m.message_type       = resolved_type
          m.status             = :received
          m.from_phone_number  = @parsed.from_phone
          m.to_phone_number    = account.phone_number
          m.body               = body_for_type(@parsed)
          m.payload            = @parsed.raw_message
          is_new               = true
        end
      rescue ActiveRecord::RecordNotUnique
        message = conversation.messages.find_by!(provider: account.provider, external_id: @parsed.wamid)
        @event.update!(status: :processed, processed_at: Time.current)
        return
      end

      if message.previously_new_record? && Message::MEDIA_TYPES.include?(resolved_type.to_s)
        create_media_record(message, @parsed)
      end

      update_conversation_meta(conversation, message, @parsed.contact_name)
      Messaging::FetchContactProfileJob.perform_later(conversation.id) if conversation.contact_profile_stale?

      @event.update!(status: :processed, processed_at: Time.current)

      Messaging::Events::Publish.call("message.received", message) if message.previously_new_record?
    end

    def process_status
      account = resolve_account(@parsed.account_phone_number_id)
      return ignore_event("unknown phone_number_id: #{@parsed.account_phone_number_id}") unless account

      @event.update!(messaging_account: account)

      message = Message.find_by(provider: account.provider, external_id: @parsed.wamid)
      return ignore_event("unknown wamid: #{@parsed.wamid}") unless message

      status_before = message.status

      message.apply_status!(@parsed.status, occurred_at: @parsed.timestamp, error: @parsed.error)

      @event.update!(status: :processed, processed_at: Time.current)

      if message.status != status_before
        event_name = status_event_name(message.status)
        Messaging::Events::Publish.call(event_name, message) if event_name
      end
    end

    def resolve_account(phone_number_id)
      # Telegram webhooks pre-resolve the account in the controller; use it directly.
      return @event.messaging_account if @event.messaging_account_id.present? &&
                                         @event.messaging_account.external_number_id == phone_number_id.to_s

      MessagingAccount.find_by(provider: @event.provider, external_number_id: phone_number_id)
    end

    def ignore_event(reason)
      @event.update!(status: :ignored, error_message: reason)
    end

    def supported_type(type)
      Message.message_types.key?(type) ? type : "unsupported"
    end

    def body_for_type(parsed)
      case parsed.type
      when "text"
        parsed.body.presence || ""
      when *Message::MEDIA_TYPES
        # Caption lives inside the media object
        parsed.raw_message.dig(parsed.type, "caption").presence ||
          "[#{parsed.type} message]"
      when "interactive"
        parsed.raw_message.dig("interactive", "button_reply", "title").presence ||
          parsed.raw_message.dig("interactive", "list_reply", "title").presence ||
          "[interactive]"
      when "location"
        lat  = parsed.raw_message.dig("location", "latitude")
        lon  = parsed.raw_message.dig("location", "longitude")
        "#{lat},#{lon}"
      else
        "[unsupported: #{parsed.type}]"
      end
    end

    def create_media_record(message, parsed)
      raw_media = parsed.raw_message.dig(parsed.type) || {}
      medium = message.create_message_medium!(
        provider_media_id: raw_media["id"],
        mime_type:         raw_media["mime_type"],
        file_size:         raw_media["file_size"]&.to_i,
        filename:          raw_media["filename"],
        caption:           raw_media["caption"],
        # Messenger / Instagram send a direct CDN URL instead of a media id.
        url:               raw_media["url"]
      )
      Messaging::DownloadInboundMediaJob.perform_later(medium.id) if medium.provider_media_id.present? || medium.url.present?
    end

    def update_conversation_meta(conversation, message, contact_name)
      attrs = {}
      attrs[:contact_name]  = contact_name if contact_name.present?
      attrs[:last_message_at]  = message.created_at
      attrs[:last_inbound_at]  = message.created_at
      attrs[:unread_count]     = conversation.unread_count + 1
      conversation.update!(attrs)
    end

    def status_event_name(status)
      case status.to_s
      when "sent"      then "message.sent"
      when "delivered" then "message.delivered"
      when "read"      then "message.read"
      when "failed"    then "message.failed"
      end
    end
  end
end
