module Api
  module V1
    module Conversations
      class MessagesController < Api::V1::BaseController
        include Rails.application.routes.url_helpers

        before_action :set_conversation

        def create
          account = @conversation.messaging_account
          mp = message_params

          if mp[:file].present?
            file = mp[:file]
            mime = file.content_type
            msg_type = mime_to_message_type(mime)

            unless MessageMedium::ALLOWED_MIME_TYPES.include?(mime)
              return render_error(message: "Unsupported file type: #{mime}", status: :unprocessable_entity)
            end

            if file.size > MessageMedium::MAX_FILE_SIZE
              return render_error(message: "File exceeds the 16 MB limit", status: :unprocessable_entity)
            end

            result = Messaging::SendMessage.call(
              account: account,
              to:      @conversation.contact_phone_number,
              type:    msg_type,
              media: {
                file:     file,
                caption:  mp[:body].presence,
                filename: file.original_filename,
                url:      nil
              }
            )
          else
            result = Messaging::SendMessage.call(
              account: account,
              to:      @conversation.contact_phone_number,
              type:    "text",
              body:    mp[:body]
            )
          end

          if result.success?
            msg = result.data
            data = {
              id:           msg.id,
              direction:    msg.direction,
              message_type: msg.message_type,
              body:         msg.body,
              status:       msg.status,
              created_at:   msg.created_at
            }

            if msg.message_medium.present?
              med = msg.message_medium
              media_url = med.file.attached? ? rails_blob_url(med.file, disposition: "inline") : med.url
              data[:media] = {
                url:       media_url,
                mime_type: med.mime_type.presence || mp[:file]&.content_type,
                filename:  med.filename,
                caption:   med.caption
              }
            end

            render_success(data: data, message: "Message sent.", status: :created)
          else
            render_error(message: result.message, errors: { code: result.code })
          end
        end

        def resend
          message = @conversation.messages.find(params[:id])
          result  = Messaging::RetryMessage.call(message)

          if result.success?
            render_success(data: { id: message.id, status: message.status }, message: "Message queued for resend.")
          else
            render_error(message: result.message, errors: { code: result.code })
          end
        end

        private

        def set_conversation
          @conversation = policy_scope(Conversation).find(params[:conversation_id])
          authorize @conversation, :show?
        end

        def message_params
          params.permit(:body, :file)
        end

        def mime_to_message_type(mime)
          case mime
          when /\Aimage\// then "image"
          when /\Avideo\// then "video"
          when /\Aaudio\// then "audio"
          else "document"
          end
        end
      end
    end
  end
end
