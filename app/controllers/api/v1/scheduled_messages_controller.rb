module Api
  module V1
    class ScheduledMessagesController < Api::V1::BaseController
      before_action :set_conversation
      before_action :set_message, only: %i[destroy]

      def index
        messages = @conversation.scheduled_messages.pending.order(scheduled_at: :asc)
        render_success(data: messages.map { |m| serialize(m) })
      end

      def create
        msg = @conversation.scheduled_messages.build(msg_params.merge(user: current_user))
        authorize msg
        msg.save!
        render_success(data: serialize(msg), status: :created)
      end

      def destroy
        authorize @message
        @message.update!(status: :cancelled)
        render_success(data: { id: @message.id })
      end

      private

      def set_conversation
        @conversation = policy_scope(Conversation).find(params[:conversation_id])
      end

      def set_message
        @message = @conversation.scheduled_messages.find(params[:id])
      end

      def msg_params
        params.require(:scheduled_message).permit(:body, :scheduled_at)
      end

      def serialize(msg)
        {
          id:           msg.id,
          body:         msg.body,
          scheduled_at: msg.scheduled_at,
          status:       msg.status
        }
      end
    end
  end
end
