module Api
  module V1
    module Conversations
      class InternalNotesController < Api::V1::BaseController
        before_action :set_conversation

        def index
          notes = @conversation.internal_notes.order(created_at: :asc)
          render_success(data: notes.map { |n| serialize(n) })
        end

        def create
          note = @conversation.internal_notes.build(note_params.merge(user: current_user))
          authorize note
          note.save!
          render_success(data: serialize(note), status: :created)
        end

        def destroy
          note = @conversation.internal_notes.find(params[:id])
          authorize note
          note.destroy!
          render_success(data: { id: note.id })
        end

        private

        def set_conversation
          @conversation = policy_scope(Conversation).find(params[:conversation_id])
        end

        def note_params
          params.require(:internal_note).permit(:body)
        end

        def serialize(note)
          {
            id:         note.id,
            body:       note.body,
            user:       { id: note.user.id, name: note.user.full_name },
            created_at: note.created_at
          }
        end
      end
    end
  end
end
