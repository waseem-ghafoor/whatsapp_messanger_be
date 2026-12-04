module Api
  module V1
    class BroadcastsController < Api::V1::BaseController
      before_action :set_broadcast, only: %i[show update destroy launch cancel]

      def index
        broadcasts = policy_scope(Broadcast).for_org(current_organization).order(created_at: :desc)
                                            .paginate(page: page, per_page: per_page)
        render_success(
          data: broadcasts.map { |b| serialize(b) },
          meta: meta_attributes(broadcasts)
        )
      end

      def show
        render_success(data: serialize(@broadcast, full: true))
      end

      def create
        broadcast = current_organization.broadcasts.build(broadcast_params.merge(user: current_user))
        authorize broadcast
        broadcast.save!
        sync_recipients!(broadcast)
        render_success(data: serialize(broadcast), status: :created)
      end

      def update
        @broadcast.update!(broadcast_params)
        sync_recipients!(@broadcast) if params[:broadcast][:contact_ids].present?
        render_success(data: serialize(@broadcast))
      end

      def destroy
        @broadcast.destroy!
        render_success(data: { id: @broadcast.id })
      end

      def launch
        @broadcast.update!(status: :scheduled, scheduled_at: params[:scheduled_at] || Time.current)
        render_success(data: serialize(@broadcast))
      end

      def cancel
        @broadcast.update!(status: :cancelled)
        render_success(data: serialize(@broadcast))
      end

      private

      def set_broadcast
        @broadcast = policy_scope(Broadcast).find(params[:id])
        authorize @broadcast
      end

      def broadcast_params
        params.require(:broadcast).permit(:name, :messaging_account_id, :scheduled_at, template_params: {})
      end

      def sync_recipients!(broadcast)
        contact_ids = Array(params[:broadcast][:contact_ids])
        return if contact_ids.empty?

        existing = broadcast.broadcast_recipients.pluck(:contact_id)
        new_ids  = contact_ids.map(&:to_s) - existing.map(&:to_s)
        new_ids.each { |cid| broadcast.broadcast_recipients.create!(contact_id: cid) }
        broadcast.update!(total_recipients: broadcast.broadcast_recipients.count)
      end

      def serialize(broadcast, full: false)
        base = {
          id:               broadcast.id,
          name:             broadcast.name,
          status:           broadcast.status,
          scheduled_at:     broadcast.scheduled_at,
          total_recipients: broadcast.total_recipients,
          sent_count:       broadcast.sent_count,
          failed_count:     broadcast.failed_count,
          progress_percent: broadcast.progress_percent,
          created_at:       broadcast.created_at
        }
        return base unless full

        base.merge(
          template_params: broadcast.template_params,
          recipients:      broadcast.broadcast_recipients.includes(:contact).map { |r|
            { contact_id: r.contact_id, contact_name: r.contact&.name, status: r.status }
          }
        )
      end
    end
  end
end
