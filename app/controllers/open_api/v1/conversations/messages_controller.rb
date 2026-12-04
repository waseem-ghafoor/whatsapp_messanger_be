module OpenApi
  module V1
    module Conversations
      class MessagesController < BaseController
        before_action { require_scope!("messages:read") }

        def index
          conversation = Conversation.for_owner(current_owner).find(params[:conversation_id])
          messages = conversation.messages.order(created_at: :asc).paginate(page: page, per_page: per_page)
          render_success(
            data: messages.map { |m| OpenApi::V1::Serializers::MessageSerializer.call(m) },
            meta: meta_attributes(messages)
          )
        end
      end
    end
  end
end
