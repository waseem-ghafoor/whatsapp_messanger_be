module Templates
  # Submit a draft (or rejected) template to Meta for review.
  # Transitions status: draft/rejected → pending.
  #
  # Usage:
  #   result = Templates::Submit.call(template, actor: current_user)
  #   result.success? # true / false
  #   result.error    # error string on failure
  class Submit
    Result = Struct.new(:success?, :error, :template, keyword_init: true)

    def self.call(template, actor: nil)
      new(template, actor: actor).call
    end

    def initialize(template, actor:)
      @template = template
      @actor    = actor
    end

    def call
      unless %w[draft rejected].include?(@template.status)
        return Result.new(success?: false, error: "Only draft or rejected templates can be submitted (current: #{@template.status})")
      end

      errors = Templates::Validate.call(
        @template.components,
        category:         @template.category,
        parameter_format: @template.parameter_format
      )
      return Result.new(success?: false, error: errors.first, template: @template) if errors.any?

      account  = @template.messaging_account
      client   = Messaging::Providers::MetaWhatsapp::Client.new(account.credentials_object)
      waba_id  = account.external_account_id
      payload  = Templates::PayloadBuilder.create_payload(@template)

      resp = client.create_template(waba_id, payload)

      @template.update!(
        provider_id:  resp["id"],
        status:       resp["status"]&.downcase || "pending",
        category:     resp["category"]&.downcase || @template.category,
        submitted_at: Time.current,
        created_by:   @actor
      )

      Result.new(success?: true, template: @template)
    rescue Messaging::Error => e
      Result.new(success?: false, error: friendly_error(e), template: @template)
    end

    private

    def friendly_error(e)
      msg = e.message
      case msg
      when /2388023/ then "Template name is blocked for 30 days after deletion."
      when /2388024/ then "Meta rejected the template: content is too similar to an existing template."
      else "Meta API error: #{msg}"
      end
    end
  end
end
