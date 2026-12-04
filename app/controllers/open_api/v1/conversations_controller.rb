module OpenApi
  module V1
    class ConversationsController < BaseController
      before_action { require_scope!("conversations:read") }

      def index
        conversations = Conversation.for_owner(current_owner)
                                    .order(last_message_at: :desc)
                                    .paginate(page: page, per_page: per_page)
        render_success(
          data: conversations.map { |c| OpenApi::V1::Serializers::ConversationSerializer.call(c) },
          meta: meta_attributes(conversations)
        )
      end

      def show
        conversation = Conversation.for_owner(current_owner).find(params[:id])
        render_success(data: OpenApi::V1::Serializers::ConversationSerializer.call(conversation))
      end
    end
  end
end
