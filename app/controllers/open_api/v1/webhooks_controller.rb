module OpenApi
  module V1
    class WebhooksController < BaseController
      before_action { require_scope!("webhooks:manage") }
      before_action :set_webhook, only: %i[show update destroy test deliveries]
      before_action :set_delivery, only: %i[resend]

      def index
        hooks = current_api_application.api_webhooks.order(created_at: :desc).paginate(page: page, per_page: per_page)
        render_success(
          data: hooks.map { |h| OpenApi::V1::Serializers::WebhookSerializer.call(h) },
          meta: meta_attributes(hooks)
        )
      end

      def show
        render_success(data: OpenApi::V1::Serializers::WebhookSerializer.call(@webhook))
      end

      def create
        raw_secret = ApiWebhook.generate_secret
        webhook    = current_api_application.api_webhooks.build(webhook_params)
        webhook.secret = raw_secret
        webhook.save!

        render_success(
          data:    OpenApi::V1::Serializers::WebhookSerializer.call(webhook, include_secret: true),
          message: "Webhook created. The secret will not be shown again.",
          status:  :created
        )
      end

      def update
        @webhook.update!(webhook_params)
        render_success(data: OpenApi::V1::Serializers::WebhookSerializer.call(@webhook))
      end

      def destroy
        @webhook.destroy!
        render_success(message: "Webhook deleted.")
      end

      def deliveries
        deliveries = @webhook.api_webhook_deliveries.order(created_at: :desc).paginate(page: page, per_page: per_page)
        render_success(
          data: deliveries.map { |d| serialize_delivery(d) },
          meta: meta_attributes(deliveries)
        )
      end

      def resend
        delivery = ApiWebhookDelivery.create!(
          webhook_event: @delivery.webhook_event,
          api_webhook:   @delivery.api_webhook,
          status:        :pending
        )
        Webhooks::DeliverJob.perform_later(delivery.id)
        render_success(data: { delivery_id: delivery.id }, message: "Delivery re-enqueued.")
      end

      def test
        json_body = Webhooks::PayloadBuilder.call("webhook.test", build_test_message)
        timestamp  = Time.current.to_i
        signature  = Webhooks::Signer.sign(secret: @webhook.secret, body: json_body, timestamp: timestamp)

        delivery = ApiWebhookDelivery.create!(
          webhook_event: WebhookEvent.create!(
            api_application: current_api_application,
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

      private

      def set_webhook
        @webhook = current_api_application.api_webhooks.find(params[:id])
      end

      def set_delivery
        webhook = current_api_application.api_webhooks.find(params[:webhook_id])
        @delivery = webhook.api_webhook_deliveries.find(params[:delivery_id])
      end

      def serialize_delivery(d)
        {
          id:              d.id,
          webhook_id:      d.api_webhook_id,
          event_type:      d.webhook_event&.event_type,
          payload:         d.webhook_event&.payload,
          status:          d.status,
          attempts:        d.attempts,
          response_status: d.response_status,
          response_body:   d.response_body,
          error_message:   d.error_message,
          delivered_at:    d.delivered_at&.iso8601,
          failed_at:       d.failed_at&.iso8601,
          last_attempt_at: d.last_attempt_at&.iso8601,
          next_retry_at:   d.next_retry_at&.iso8601,
          created_at:      d.created_at.iso8601
        }
      end

      def webhook_params
        params.permit(:url, :description, events: [])
      end

      def build_test_message
        OpenStruct.new(
          id: SecureRandom.uuid, external_id: nil, conversation_id: nil,
          messaging_account_id: nil, direction: "outbound", message_type: "text",
          status: "sent", from_phone_number: nil, to_phone_number: nil,
          body: "Test message", sent_at: nil, delivered_at: nil, read_at: nil,
          failed_at: nil, error_code: nil, error_message: nil,
          created_at: Time.current, updated_at: Time.current
        )
      end
    end
  end
end
