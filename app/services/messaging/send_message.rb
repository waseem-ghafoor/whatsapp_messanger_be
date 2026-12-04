module Messaging
  class SendMessage
    MAX_BODY_LENGTH = 4096

    def self.call(account:, to:, type: "text", body: nil, media: nil, template: nil, interactive: nil)
      new(
        account:     account,
        to:          to,
        type:        type,
        body:        body,
        media:       media,
        template:    template,
        interactive: interactive
      ).call
    end

    def initialize(account:, to:, type:, body:, media: nil, template: nil, interactive: nil)
      @account     = account
      @to          = to
      @type        = type.to_s
      @body        = body
      @media       = media || {}
      @template    = template || {}
      @interactive = interactive || {}
    end

    def call
      unless @account.sendable?
        return Messaging::Result.failure(
          code: "WHATSAPP_NOT_CONNECTED",
          message: "Account is not connected or has no credentials"
        )
      end

      normalized = normalize_recipient
      if normalized.nil?
        return Messaging::Result.failure(
          code: "INVALID_PHONE_NUMBER",
          message: "#{@to.inspect} is not a valid recipient for this #{@account.channel} account"
        )
      end

      if @account.whatsapp? && normalized == @account.phone_number
        return Messaging::Result.failure(
          code: "INVALID_PHONE_NUMBER",
          message: "Cannot send a message to the account's own phone number"
        )
      end

      # Validate body for text messages
      if @type == "text"
        if @body.blank? || @body.length > MAX_BODY_LENGTH
          return Messaging::Result.failure(
            code: "INVALID_MESSAGE",
            message: "Message body must be present and at most #{MAX_BODY_LENGTH} characters"
          )
        end
      end

      # Validate media messages have a URL or attachment
      if Message::MEDIA_TYPES.include?(@type)
        if @media[:url].blank? && @media[:file].blank?
          return Messaging::Result.failure(
            code: "INVALID_MESSAGE",
            message: "Media message requires a url or file"
          )
        end
      end

      # Template validation
      if @type == "template" && @template[:name].blank?
        return Messaging::Result.failure(
          code: "INVALID_MESSAGE",
          message: "Template message requires template[name]"
        )
      end

      # 24-hour service window check (templates are exempt)
      unless @type == "template"
        conversation = Conversation.find_by(
          messaging_account: @account,
          contact_phone_number: normalized
        )
        if outside_service_window?(conversation)
          return Messaging::Result.failure(
            code: "OUTSIDE_SERVICE_WINDOW",
            message: "No inbound message from this contact in the last 24 hours; use a template message instead"
          )
        end
      end

      begin
        transcode_audio!
      rescue Messaging::AudioTranscoder::Error => e
        return Messaging::Result.failure(code: "MEDIA_CONVERSION_FAILED", message: e.message)
      end

      conversation = Conversation.find_or_create_by!(
        messaging_account: @account,
        contact_phone_number: normalized
      )

      message = build_message(conversation, normalized)

      Messaging::SendMessageJob.perform_later(message.id)

      Messaging::Result.success(message)
    end

    private

    # WhatsApp recipients are E.164 phone numbers. Other channels (Messenger,
    # Instagram, Telegram) address contacts by a provider-scoped ID, stored
    # verbatim as contact_phone_number by the inbound webhook, so it is used as-is.
    RECIPIENT_ID_RE = /\A[A-Za-z0-9_\-]{1,64}\z/

    def normalize_recipient
      if @account.whatsapp?
        normalized = Messaging::PhoneNumber.normalize(@to.to_s)
        Messaging::PhoneNumber.valid?(normalized) ? normalized : nil
      else
        id = @to.to_s.strip
        id.match?(RECIPIENT_ID_RE) ? id : nil
      end
    end

    # Uploaded audio is converted to the format the recipient's app plays;
    # browsers record voice notes in formats the apps accept but can't play.
    def transcode_audio!
      return unless @type == "audio" && @media[:file].present?

      out = Messaging::AudioTranscoder.call(file: @media[:file], provider: @account.provider, filename: @media[:filename])
      @media = @media.merge(
        file:     { io: out.io, filename: out.filename, content_type: out.content_type, identify: false },
        filename: out.filename,
        caption:  nil
      )
    end

    def outside_service_window?(conversation)
      return true if conversation.nil?
      return true if conversation.last_inbound_at.nil?

      conversation.last_inbound_at < 24.hours.ago
    end

    def build_message(conversation, normalized)
      msg_attrs = {
        messaging_account: @account,
        provider:          @account.provider,
        direction:         :outbound,
        message_type:      @type,
        status:            :pending,
        to_phone_number:   normalized,
        from_phone_number: @account.phone_number
      }

      case @type
      when "text"
        msg_attrs[:body] = @body
      when *Message::MEDIA_TYPES
        msg_attrs[:body] = @media[:caption].to_s
      when "template"
        msg_attrs[:body]    = "[template: #{@template[:name]}]"
        msg_attrs[:payload] = { "template" => @template.stringify_keys }
      when "interactive"
        msg_attrs[:body]    = "[interactive]"
        msg_attrs[:payload] = { "interactive" => @interactive.stringify_keys }
      end

      message = conversation.messages.create!(msg_attrs)

      if Message::MEDIA_TYPES.include?(@type)
        message.create_message_medium!(
          url:     @media[:url],
          caption: @media[:caption],
          filename: @media[:filename]
        )

        # If a file was uploaded, attach it to Active Storage
        if @media[:file].present?
          message.message_medium.file.attach(@media[:file])
        end
      end

      message
    end
  end
end
