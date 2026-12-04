module Api
  module V1
    class ApiWebhooksController < BaseController
      before_action :set_webhook, only: %i[show deliveries]

      def show
        render_success(data: serialize(@webhook))
      end

      def deliveries
        deliveries = @webhook.api_webhook_deliveries
                             .order(created_at: :desc)
                             .paginate(page: page, per_page: per_page)
        render_success(
          data: deliveries.map { |d| serialize_delivery(d) },
          meta: meta_attributes(deliveries)
        )
      end

      private

      def set_webhook
        @webhook = ApiWebhook.joins(:api_application)
                             .where(api_applications: { organization: current_organization })
                             .find(params[:id])
      end

      def serialize(webhook)
        {
          id:                   webhook.id,
          api_application_id:   webhook.api_application_id,
          url:                  webhook.url,
          events:               webhook.events,
          status:               webhook.status,
          description:          webhook.description,
          consecutive_failures: webhook.consecutive_failures,
          last_delivery_at:     webhook.last_delivery_at&.iso8601,
          created_at:           webhook.created_at.iso8601
        }
      end

      def serialize_delivery(d)
        {
          id:              d.id,
          status:          d.status,
          attempts:        d.attempts,
          response_status: d.response_status,
          response_body:   d.response_body,
          error_message:   d.error_message,
          delivered_at:    d.delivered_at&.iso8601,
          last_attempt_at: d.last_attempt_at&.iso8601,
          next_retry_at:   d.next_retry_at&.iso8601,
          created_at:      d.created_at.iso8601
        }
      end
    end
  end
end
