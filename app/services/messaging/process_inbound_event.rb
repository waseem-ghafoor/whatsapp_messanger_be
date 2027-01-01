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
      when Providers::MetaWhatsapp::WebhookParser::ParsedTemplateUpdate
        process_template_update
      when Providers::MetaWhatsapp::WebhookParser::ParsedThread,
           Providers::MetaWhatsapp::WebhookParser::ParsedAppContacts,
           Providers::MetaWhatsapp::WebhookParser::ParsedAppDisconnect
        ProcessAppItem.call(@event, @parsed)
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
      new_conversation = conversation.previously_new_record?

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
      Conversations::AutoAssign.call(conversation) if new_conversation && conversation.assigned_user_id.nil?
      Messaging::FetchContactProfileJob.perform_later(conversation.id) if conversation.contact_profile_stale?

      @event.update!(status: :processed, processed_at: Time.current)

      return unless message.previously_new_record?

      Realtime.message_changed(message)
      Notifications::MessageReceived.call(message)
      Messaging::Events::Publish.call("message.received", message)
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
      conversation.reopen_for_inbound!
    end

    def status_event_name(status)
      case status.to_s
      when "sent"      then "message.sent"
      when "delivered" then "message.delivered"
      when "read"      then "message.read"
      when "failed"    then "message.failed"
      end
    end

    # ── Template lifecycle updates from Meta ────────────────────────────────

    STATUS_MAP = {
      "APPROVED"         => "approved",
      "PENDING"          => "pending",
      "REJECTED"         => "rejected",
      "PAUSED"           => "paused",
      "DISABLED"         => "disabled",
      "IN_APPEAL"        => "in_appeal",
      "LIMIT_EXCEEDED"   => "limit_exceeded",
      "PENDING_DELETION" => "pending_deletion",
      "DELETED"          => "deleted"
    }.freeze

    def process_template_update
      tmpl = find_template_from_update
      unless tmpl
        @event.update!(status: :ignored, error_message: "Template not found for update: id=#{@parsed.template_id} name=#{@parsed.template_name}")
        return
      end

      attrs = {}

      case @parsed.event
      when :status
        new_status = STATUS_MAP[@parsed.status] || @parsed.status&.downcase
        attrs[:status]           = new_status if new_status.present?
        attrs[:rejection_reason] = @parsed.rejection_reason if @parsed.rejection_reason.present?
        attrs[:approved_at]      = Time.current if new_status == "approved"
      when :quality
        attrs[:quality_score] = @parsed.quality_score if @parsed.quality_score.present?
      when :category
        attrs[:previous_category] = @parsed.previous_category if @parsed.previous_category.present?
        attrs[:category]          = @parsed.new_category      if @parsed.new_category.present?
      when :components
        attrs[:components] = @parsed.components if @parsed.components.present?
      end

      tmpl.update!(attrs) if attrs.any?

      @event.update!(status: :processed, processed_at: Time.current)

      # A template Meta stops allowing pauses (not cancels) its broadcasts, so
      # they can resume from where they stopped once it is approved again.
      if tmpl.status.present? && !tmpl.approved? && tmpl.id.present?
        Broadcast.where(message_template_id: tmpl.id, status: %w[scheduled running]).find_each do |bc|
          bc.pause!("Template is #{tmpl.status} at Meta")
          Rails.logger.warn("[ProcessInboundEvent] Paused broadcast #{bc.id} because template #{tmpl.id} is #{tmpl.status}")
        end
      end

      Messaging::Events::Publish.call("template.updated", tmpl)
    end

    def find_template_from_update
      scope = MessageTemplate
      if @parsed.template_id.present?
        tmpl = scope.find_by(provider_id: @parsed.template_id)
        return tmpl if tmpl
      end
      # Fallback: match by name on account (best-effort; may be nil)
      scope.joins(:messaging_account)
           .where(message_templates: { name: @parsed.template_name })
           .order(created_at: :desc)
           .first
    end
  end
end
