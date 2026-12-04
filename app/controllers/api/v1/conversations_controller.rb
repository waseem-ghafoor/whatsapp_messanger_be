module Api
  module V1
    class ConversationsController < Api::V1::BaseController
      include Rails.application.routes.url_helpers
      before_action :set_conversation, only: %i[show update assign label unlabel bulk_update]

      def index
        conversations = policy_scope(Conversation).order(last_message_at: :desc)

        conversations = conversations.where(status: params[:status]) if params[:status].present?
        conversations = conversations.where(priority: params[:priority]) if params[:priority].present?
        conversations = conversations.assigned_to(params[:assigned_user_id]) if params[:assigned_user_id].present?
        conversations = conversations.unassigned if params[:unassigned] == "true"
        conversations = conversations.with_label(params[:label_id]) if params[:label_id].present?
        conversations = conversations.search_contact(params[:q]) if params[:q].present?

        conversations = conversations.paginate(page: page, per_page: per_page)

        render_success(
          data: conversations.map { |c| serialize_summary(c) },
          meta: meta_attributes(conversations)
        )
      end

      def show
        messages = @conversation.messages
                                .order(created_at: :asc)
                                .paginate(page: page, per_page: per_page)

        render_success(data: {
          meta:     serialize_meta(@conversation),
          messages: messages.map { |m| serialize_message(m) }
        })
      end

      def update
        @conversation.update!(conversation_params)
        render_success(data: serialize_meta(@conversation))
      end

      def assign
        user = params[:user_id].present? ? current_organization.users.find(params[:user_id]) : nil
        @conversation.update!(assigned_user: user)
        render_success(data: serialize_meta(@conversation))
      end

      def label
        label = current_organization.labels.find(params[:label_id])
        @conversation.labelings.find_or_create_by!(label: label)
        render_success(data: serialize_meta(@conversation))
      end

      def unlabel
        label = current_organization.labels.find(params[:label_id])
        @conversation.labelings.where(label: label).destroy_all
        render_success(data: serialize_meta(@conversation))
      end

      def bulk_update
        ids    = Array(params[:conversation_ids])
        convos = policy_scope(Conversation).where(id: ids)

        convos.update_all(bulk_attrs) if bulk_attrs.present?
        render_success(data: { updated: convos.count })
      end

      private

      def set_conversation
        @conversation = policy_scope(Conversation).find(params[:id])
        authorize @conversation
      end

      def conversation_params
        params.require(:conversation).permit(:status, :priority, :snoozed_until)
      end

      def bulk_attrs
        allowed = %i[status assigned_user_id priority]
        params.permit(*allowed).to_h.compact
      end

      def serialize_summary(c)
        last = c.messages.order(created_at: :desc).first
        {
          id:              c.id,
          contact_id:      c.contact_id,
          contact_name:    c.contact_name,
          contact_phone:   c.contact_phone_number,
          last_message:    last&.body,
          last_message_at: c.last_message_at,
          unread_count:    c.unread_count,
          status:          c.status,
          priority:        c.priority,
          assigned_user:   serialize_assigned_user(c.assigned_user),
          labels:          c.labels.map { |l| serialize_label(l) },
          sla_breach_at:   c.sla_breach_at
        }
      end

      def serialize_meta(c)
        {
          id:              c.id,
          contact_id:      c.contact_id,
          contact_name:    c.contact_name,
          contact_phone:   c.contact_phone_number,
          status:          c.status,
          priority:        c.priority,
          snoozed_until:   c.snoozed_until,
          resolved_at:     c.resolved_at,
          assigned_user:   serialize_assigned_user(c.assigned_user),
          labels:          c.labels.map { |l| serialize_label(l) },
          sla_policy:      c.sla_policy ? { id: c.sla_policy.id, name: c.sla_policy.name } : nil,
          first_response_at: c.first_response_at,
          sla_breach_at:   c.sla_breach_at
        }
      end

      def serialize_assigned_user(user)
        user ? { id: user.id, name: user.full_name } : nil
      end

      def serialize_message(m)
        base = {
          id:             m.id,
          direction:      m.direction,
          message_type:   m.message_type,
          body:           m.body,
          status:         m.status,
          created_at:     m.created_at,
          failure_reason: m.error_message
        }

        if m.message_medium.present?
          med = m.message_medium
          media_url = if med.file.attached?
            rails_blob_url(med.file, disposition: "inline")
          else
            med.url
          end
          base[:media] = {
            url:       media_url,
            mime_type: med.mime_type,
            filename:  med.filename,
            caption:   med.caption
          }
        end

        base
      end
    end
  end
end
