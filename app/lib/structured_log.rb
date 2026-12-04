# frozen_string_literal: true

# WA-008: Structured logging helper.
#
# Logs a fixed schema keyed by the platform identifiers from spec §38.
# All values are logged as-is (no interpolation), so Rails parameter filtering
# applies normally to the JSON payload.
#
# Usage:
#   StructuredLog.call(
#     event:                   "message.sent",
#     message_id:              msg.id,
#     conversation_id:         msg.conversation_id,
#     account_id:              account.id,
#     provider_message_id:     msg.provider_message_id,
#     webhook_event_id:        nil,
#     delivery_id:             nil,
#     api_application_id:      token&.api_application_id
#   )
#
# Only the keys listed in PERMITTED_KEYS are written; every other key is silently
# dropped to prevent ad-hoc data leaking into the structured log line.
module StructuredLog
  # Identifiers from spec §38 plus a mandatory event tag.
  PERMITTED_KEYS = %i[
    event
    message_id
    conversation_id
    account_id
    provider_message_id
    webhook_event_id
    delivery_id
    api_application_id
  ].freeze

  # @param severity [Symbol] :debug | :info | :warn | :error (default :info)
  # @param kwargs   [Hash]   keys restricted to PERMITTED_KEYS
  def self.call(severity: :info, **kwargs)
    payload = kwargs.slice(*PERMITTED_KEYS)
    # Always include the event key so log consumers can filter by it.
    payload[:event] ||= "untagged"
    Rails.logger.tagged("structured") { Rails.logger.public_send(severity, payload.to_json) }
  end
end
