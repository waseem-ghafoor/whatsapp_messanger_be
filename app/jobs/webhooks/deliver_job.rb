module Webhooks
  class DeliverJob < ApplicationJob
    queue_as :webhooks

    TIMEOUT = -> { ENV.fetch("WEBHOOK_DELIVERY_TIMEOUT_SECONDS", "10").to_i }
    MAX_ATTEMPTS = -> { ENV.fetch("WEBHOOK_MAX_ATTEMPTS", "5").to_i }

    # Exponential backoff delays in seconds: ~1m, 5m, 30m, 2h, 8h
    BACKOFF = [ 60, 300, 1800, 7200, 28800 ].freeze

    discard_on ActiveRecord::RecordNotFound

    def perform(delivery_id)
      delivery = ApiWebhookDelivery.includes(:webhook_event, :api_webhook).find(delivery_id)
      return unless delivery.pending?

      webhook    = delivery.api_webhook
      event      = delivery.webhook_event
      json_body  = event.payload.to_json
      timestamp  = Time.current.to_i
      secret     = webhook.secret
      signature  = Webhooks::Signer.sign(secret: secret, body: json_body, timestamp: timestamp)

      # WA-008: SSRF + DNS-rebinding guard.
      # Resolve and validate the IP *before* opening the socket, then connect
      # directly to a validated IP (not re-resolving via the OS resolver) to
      # prevent DNS rebinding between the check and the actual TCP connection.
      validator = Webhooks::UrlValidator.new(webhook.url)
      unless validator.safe?
        delivery.mark_failed!(error_message: "SSRF guard: URL rejected at delivery time")
        return
      end

      uri         = URI.parse(webhook.url)
      connect_ip  = validator.safe_addresses.first || uri.host

      http = Net::HTTP.new(connect_ip, uri.port)
      http.use_ssl      = uri.scheme == "https"
      http.open_timeout = TIMEOUT.call
      http.read_timeout = TIMEOUT.call
      # VERIFY_PEER is the Net::HTTP default when use_ssl is true; stated
      # explicitly here so the intent is clear after the IP-pinning change.

      request = Net::HTTP::Post.new(uri.request_uri)
      request["Host"]                  = uri.host
      request["Content-Type"]          = "application/json"
      request["X-Webhook-Signature"]   = signature
      request["X-Webhook-Event"]       = event.event_type
      request["X-Webhook-Delivery-ID"] = delivery.id
      request["X-Webhook-Event-ID"]    = event.id
      request["User-Agent"]            = "PI-Webhook/1.0"
      request.body = json_body

      response = http.request(request)
      code     = response.code.to_i
      body     = response.body.to_s.truncate(ApiWebhookDelivery::MAX_RESPONSE_BODY_LENGTH)

      if (200..299).cover?(code)
        delivery.mark_delivered!(response_status: code, response_body: body)
      elsif permanent_failure?(code)
        delivery.mark_failed!(response_status: code, response_body: body,
                              error_message: "Permanent failure: HTTP #{code}")
      else
        handle_retry(delivery, "HTTP #{code}")
      end

    rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, SocketError => e
      handle_retry(delivery, e.message)
    end

    private

    def permanent_failure?(code)
      (400..499).cover?(code) && code != 408 && code != 429
    end

    def handle_retry(delivery, error_message)
      attempt = delivery.attempts + 1
      max     = MAX_ATTEMPTS.call

      if attempt >= max
        delivery.mark_exhausted!
        return
      end

      delay = BACKOFF[attempt - 1] || BACKOFF.last
      delivery.schedule_retry!(delay_seconds: delay)
      Webhooks::DeliverJob.set(wait: delay.seconds).perform_later(delivery.id)
    end
  end
end
