module OpenApi
  module V1
    class MessagesController < BaseController
      before_action(only: [ :create ]) { require_scope!("messages:write") }
      before_action(only: [ :show ])   { require_scope!("messages:read") }

      def create
        account = MessagingAccount.whatsapp.for_owner(current_owner).find_by(id: params[:whatsapp_account_id])
        unless account
          return render_api_error(code: WHATSAPP_ACCOUNT_NOT_FOUND,
                                  message: "WhatsApp account not found.",
                                  status: :not_found)
        end

        # Idempotency via client_reference
        if (ref = params[:client_reference].presence)
          existing = Message.joins(conversation: :messaging_account)
                            .where(messaging_accounts: { organization: current_owner })
                            .find_by("messages.payload @> ?", { client_reference: ref }.to_json)
          if existing
            return render_success(data: OpenApi::V1::Serializers::MessageSerializer.call(existing), status: :ok)
          end
        end

        result = Messaging::SendMessage.call(
          account:     account,
          to:          params[:to],
          type:        params.fetch(:type, "text"),
          body:        params.dig(:text, :body),
          media:       media_params,
          template:    template_params,
          interactive: interactive_params
        )

        if result.success?
          msg = result.data
          if ref
            msg.payload = msg.payload.merge("client_reference" => ref)
            msg.save!
          end
          render_success(data: OpenApi::V1::Serializers::MessageSerializer.call(msg), status: :created)
        else
          status = result.code == "OUTSIDE_SERVICE_WINDOW" ? :unprocessable_entity : :unprocessable_entity
          render_api_error(code: result.code, message: result.message, status: status)
        end
      end

      def show
        message = Message.joins(conversation: :messaging_account)
                         .where(messaging_accounts: { organization: current_owner })
                         .find(params[:id])
        render_success(data: OpenApi::V1::Serializers::MessageSerializer.call(message))
      end

      private

      def media_params
        return {} unless params[:image] || params[:video] || params[:document] || params[:audio]

        type_key = %w[image video document audio].find { |t| params[t].present? }
        return {} unless type_key

        raw = params[type_key]
        {
          url:      raw[:url],
          caption:  raw[:caption],
          filename: raw[:filename],
          file:     raw[:file]
        }.compact
      end

      def template_params
        return {} unless params[:template]

        {
          name:       params.dig(:template, :name),
          language:   params.dig(:template, :language),
          components: params.dig(:template, :components) || []
        }.compact
      end

      def interactive_params
        return {} unless params[:interactive]

        params.require(:interactive).permit!.to_h
      end
    end
  end
end
