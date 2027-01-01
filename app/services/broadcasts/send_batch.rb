module Broadcasts
  # Hands the next batch of pending recipients to the normal send pipeline
  # (Messaging::SendMessage → SendMessageJob). Each recipient is claimed with
  # a conditional UPDATE, so overlapping jobs never send to anyone twice.
  class SendBatch
    BATCH_SIZE = 50

    def self.call(broadcast) = new(broadcast).call

    def initialize(broadcast)
      @broadcast = broadcast
      @template  = broadcast.message_template
      @account   = broadcast.messaging_account
      @resolver  = VariableResolver.new(@template, broadcast.template_params)
    end

    # Returns :more when pending recipients remain, :done otherwise.
    def call
      return :done unless @broadcast.reload.running?

      problem = blocking_problem
      if problem
        @broadcast.pause!(problem)
        return :done
      end

      @broadcast.broadcast_recipients.pending.includes(:contact)
                .order(:created_at, :id).limit(BATCH_SIZE).each do |recipient|
        break unless @broadcast.reload.running?
        next unless claim(recipient)

        deliver(recipient)
      end

      @broadcast.refresh_counters!
      finish_if_done
    end

    private

    # Conditions that stop the whole run rather than one recipient.
    def blocking_problem
      return "Template is #{@template.status} at Meta" unless @template.reload.approved?
      return "WhatsApp account is disconnected" unless @account.reload.sendable?
      nil
    end

    def claim(recipient)
      BroadcastRecipient.where(id: recipient.id, status: "pending")
                        .update_all(status: "queued", updated_at: Time.current) == 1
    end

    def deliver(recipient)
      contact = recipient.contact
      return skip(recipient, "Contact opted out of marketing") unless contact.opted_in?

      resolved = @resolver.resolve(contact)
      return skip(recipient, "No value for #{resolved.missing.join(', ')}") unless resolved.ok?

      result = Messaging::SendMessage.call(
        account:  @account,
        to:       contact.phone_number,
        type:     "template",
        template: {
          name:       @template.name,
          language:   @template.language,
          components: Templates::PayloadBuilder.send_components(
            @template, variables: resolved.variables, header_media: resolved.header_media
          )
        }
      )

      if result.success?
        message = result.data
        recipient.update!(message: message, variables: resolved.variables)
        # SendMessageJob may already have moved the message on before the link existed.
        recipient.sync_from_message!(message.reload) unless message.pending?
      elsif result.code == "INVALID_PHONE_NUMBER"
        skip(recipient, result.message)
      else
        recipient.update!(status: "failed", error_message: result.message.to_s.truncate(255))
      end
    rescue StandardError => e
      Rails.logger.error("[Broadcasts::SendBatch] recipient #{recipient.id}: #{e.class}: #{e.message}")
      recipient.update_columns(status: "failed", error_message: "#{e.class}: #{e.message}".truncate(255))
    end

    def skip(recipient, reason)
      recipient.update!(status: "skipped", error_message: reason.to_s.truncate(255))
    end

    def finish_if_done
      return :more if @broadcast.broadcast_recipients.pending.exists?

      Broadcast.where(id: @broadcast.id, status: "running")
               .update_all(status: "completed", completed_at: Time.current, updated_at: Time.current)
      :done
    end
  end
end
