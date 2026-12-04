module Api
  module V1
    class WebhooksController < Api::V1::BaseController
      before_action :set_webhook, only: %i[show update destroy test delivery_logs]
      before_action :set_delivery, only: %i[resend_delivery]

      def index
        hooks = org_webhooks.order(created_at: :desc)
        render_success(data: hooks.map { |h| serialize(h) })
      end

      def show
        render_success(data: serialize(@webhook))
      end

      def create
        app        = find_or_create_app
        raw_secret = ApiWebhook.generate_secret
        webhook    = app.api_webhooks.build(webhook_create_params)
        webhook.secret = raw_secret
        webhook.save!

        render_success(
          data:    serialize(webhook, secret: raw_secret),
          message: "Webhook created. The secret will not be shown again.",
          status:  :created
        )
      end

      def update
        attrs = webhook_update_params
        if attrs.key?(:enabled)
          attrs[:status] = attrs.delete(:enabled) ? "active" : "disabled"
        end
        @webhook.update!(attrs)
        render_success(data: serialize(@webhook))
      end

      def destroy
        @webhook.destroy!
        render_success(message: "Webhook deleted.")
      end

      def test
        app        = @webhook.api_application
        json_body  = Webhooks::PayloadBuilder.call("webhook.test", build_test_message)
        timestamp  = Time.current.to_i
        signature  = Webhooks::Signer.sign(secret: @webhook.secret, body: json_body, timestamp: timestamp)

        delivery = ApiWebhookDelivery.create!(
          webhook_event: WebhookEvent.create!(
            api_application: app,
            event_type:      "webhook.test",
            resource_type:   "webhook",
            resource_id:     @webhook.id,
            payload:         JSON.parse(json_body)
          ),
          api_webhook: @webhook,
          status: :pending
        )

        Webhooks::DeliverJob.perform_later(delivery.id)

        render_success(data: { delivery_id: delivery.id }, message: "Test delivery enqueued.")
      end

      def delivery_logs
        deliveries = @webhook.api_webhook_deliveries.order(created_at: :desc).paginate(page: page, per_page: per_page)
        render_success(
          data: deliveries.map { |d| serialize_delivery(d) },
          meta: meta_attributes(deliveries)
        )
      end

      def resend_delivery
        new_delivery = ApiWebhookDelivery.create!(
          webhook_event: @delivery.webhook_event,
          api_webhook:   @delivery.api_webhook,
          status:        :pending
        )
        Webhooks::DeliverJob.perform_later(new_delivery.id)
        render_success(data: { delivery_id: new_delivery.id }, message: "Delivery re-enqueued.")
      end

      private

      def org_webhooks
        ApiWebhook.joins(:api_application)
                  .where(api_applications: { organization: current_organization })
      end

      def set_webhook
        @webhook = org_webhooks.find(params[:id])
      end

      def set_delivery
        @webhook = org_webhooks.find(params[:webhook_id])
        @delivery = @webhook.api_webhook_deliveries.find(params[:delivery_id])
      end

      def find_or_create_app
        ApiApplication.find_or_create_by!(organization: current_organization, user: current_user, name: "Default") do |a|
          a.status = "active"
        end
      end

      def webhook_create_params
        params.permit(:url, :description, events: [])
      end

      def webhook_update_params
        params.permit(:url, :description, :enabled, events: [])
      end

      def serialize(webhook, secret: nil)
        h = {
          id:         webhook.id,
          url:        webhook.url,
          events:     webhook.events,
          enabled:    webhook.active?,
          status:     webhook.status,
          created_at: webhook.created_at
        }
        h[:secret] = secret if secret
        h
      end

      def serialize_delivery(d)
        status = case d.status
                 when "delivered" then "success"
                 when "failed", "exhausted" then "failed"
                 else "pending"
                 end
        {
          id:              d.id,
          webhook_id:      d.api_webhook_id,
          event:           d.webhook_event&.event_type,
          payload:         d.webhook_event&.payload,
          status:          status,
          attempts:        d.attempts,
          response_code:   d.response_status,
          response_body:   d.response_body,
          error_message:   d.error_message,
          delivered_at:    d.delivered_at&.iso8601,
          failed_at:       d.failed_at&.iso8601,
          next_retry_at:   d.next_retry_at&.iso8601,
          created_at:      d.created_at.iso8601,
          last_attempt_at: d.last_attempt_at&.iso8601
        }
      end

      def build_test_message
        OpenStruct.new(
          id: SecureRandom.uuid, external_id: nil, conversation_id: nil,
          messaging_account_id: nil, direction: "outbound", message_type: "text",
          status: "sent", from_phone_number: nil, to_phone_number: nil,
          body: "Test message from webhook test.", sent_at: nil,
          delivered_at: nil, read_at: nil, failed_at: nil,
          error_code: nil, error_message: nil,
          created_at: Time.current, updated_at: Time.current
        )
      end
    end
  end
end
