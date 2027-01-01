module Messaging
  # Processes what Meta sends for a number that is also in use in the WhatsApp
  # Business phone app ("coexistence"): messages sent from the phone, the
  # phone's chat history and its address book, and the phone disconnecting us.
  #
  # None of these are new customer messages, so they never raise the unread
  # count, notify anyone, auto-assign, or open the 24-hour reply window.
  class ProcessAppItem < ProcessInboundEvent
    Parser = Providers::MetaWhatsapp::WebhookParser

    HISTORY_STATUS = {
      "pending" => "sent", "sent" => "sent", "delivered" => "delivered",
      "read" => "read", "played" => "read", "error" => "failed"
    }.freeze

    def call
      case @parsed
      when Parser::ParsedThread        then process_thread
      when Parser::ParsedAppContacts   then process_contacts
      when Parser::ParsedAppDisconnect then process_disconnect
      end
    end

    private

    def process_thread
      account = resolve_account(@parsed.account_phone_number_id)
      return ignore_event("unknown phone_number_id: #{@parsed.account_phone_number_id}") unless account

      @event.update!(messaging_account: account)
      conversation = nil

      @parsed.messages.each do |item|
        # One malformed message must not lose the rest of a history chunk.
        conversation ||= find_conversation(account)
        save_message(account, conversation, item)
      rescue ActiveRecord::RecordInvalid => e
        Rails.logger.warn("[ProcessAppItem] skipped wamid=#{item.parsed.wamid}: #{e.message}")
      end

      Realtime.conversation_changed(conversation) if conversation && @parsed.historical
      @event.update!(status: :processed, processed_at: Time.current)
    end

    def find_conversation(account)
      conversation = Conversation.find_or_create_by!(
        messaging_account: account, contact_phone_number: @parsed.contact_phone
      )
      name = account.app_contact_names[@parsed.contact_phone]
      conversation.update!(contact_name: name) if conversation.contact_name.blank? && name.present?
      conversation
    end

    def save_message(account, conversation, item)
      parsed   = item.parsed
      existing = Message.find_by(provider: account.provider, external_id: parsed.wamid)
      return fill_placeholder(existing, parsed) if existing

      attrs = {
        messaging_account: account, provider: account.provider, external_id: parsed.wamid,
        direction: item.direction, message_type: supported_type(parsed.type), body: body_for_type(parsed),
        from_phone_number: item.direction == :outbound ? account.phone_number : @parsed.contact_phone,
        to_phone_number:   item.direction == :outbound ? @parsed.contact_phone : account.phone_number,
        payload: parsed.raw_message, created_at: parsed.timestamp, skip_realtime: @parsed.historical
      }.merge(status_attrs(item))

      message = Message.transaction(requires_new: true) { conversation.messages.create!(attrs) }
      add_media(message, parsed)

      if conversation.last_message_at.nil? || conversation.last_message_at < message.created_at
        conversation.update!(last_message_at: message.created_at)
      end
    rescue ActiveRecord::RecordNotUnique
      # Delivered twice at once; the other delivery saved it.
    end

    def status_attrs(item)
      return { status: :received } if item.direction == :inbound

      { status: HISTORY_STATUS.fetch(item.status.to_s.downcase, "sent"), sent_at: item.parsed.timestamp }
    end

    # History lists media as "media_placeholder"; the real media follows in a
    # later webhook with the same message id.
    def fill_placeholder(message, parsed)
      return unless message.payload["type"] == Parser::MEDIA_PLACEHOLDER && parsed.type != Parser::MEDIA_PLACEHOLDER

      message.update!(message_type: supported_type(parsed.type), body: body_for_type(parsed), payload: parsed.raw_message)
      add_media(message, parsed)
    end

    def add_media(message, parsed)
      create_media_record(message, parsed) if Message::MEDIA_TYPES.include?(parsed.type)
    end

    def body_for_type(parsed)
      parsed.type == Parser::MEDIA_PLACEHOLDER ? "[media message]" : super
    end

    # The phone's address book is private, so it only names conversations: it
    # does not become Contacts, which broadcasts could then message.
    def process_contacts
      account = resolve_account(@parsed.account_phone_number_id)
      return ignore_event("unknown phone_number_id: #{@parsed.account_phone_number_id}") unless account

      account.with_lock do
        names = account.app_contact_names.dup
        @parsed.contacts.each do |c|
          c[:name].present? ? names[c[:phone]] = c[:name] : names.delete(c[:phone])
        end
        account.update!(settings: account.settings.merge("app_contact_names" => names))
      end

      named = @parsed.contacts.select { |c| c[:name].present? }.to_h { |c| [ c[:phone], c[:name] ] }
      account.conversations.where(contact_phone_number: named.keys, contact_name: [ nil, "" ]).find_each do |conversation|
        conversation.update!(contact_name: named[conversation.contact_phone_number])
      end

      @event.update!(messaging_account: account, status: :processed, processed_at: Time.current)
    end

    def process_disconnect
      accounts = MessagingAccount.where(provider: @event.provider, external_account_id: @parsed.waba_id, status: "connected")
      accounts.find_each do |account|
        account.update!(status: :error, last_error: "WhatsApp disconnected this number (#{@parsed.reason}). Reconnect it to keep receiving messages.")
      end
      @event.update!(status: :processed, processed_at: Time.current)
    end
  end
end
