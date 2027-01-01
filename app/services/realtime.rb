# Pushes events to signed-in browsers over Action Cable (see InboxChannel).
#
# Conversation and message events carry ids, not content: the browser reloads
# what it is showing through the API, so authorization and serialization stay
# in one place.
module Realtime
  module_function

  def organization_stream(organization_id) = "inbox:#{organization_id}"
  def user_stream(user_id, organization_id) = "inbox:#{organization_id}:user:#{user_id}"

  # A message was added, or its status or media changed.
  def message_changed(message)
    to_organization(message.messaging_account.organization_id,
                    type: "message.changed", conversation_id: message.conversation_id, message_id: message.id)
  end

  # Status, assignment, contact details or unread count changed.
  def conversation_changed(conversation)
    to_organization(conversation.messaging_account.organization_id,
                    type: "conversation.changed", conversation_id: conversation.id,
                    contact_name: conversation.contact_name.presence || conversation.contact_phone_number,
                    contact_avatar_url: conversation.contact_avatar_url)
  end

  def to_organization(organization_id, payload) = broadcast(organization_stream(organization_id), payload)
  def to_user(user_id, organization_id, payload) = broadcast(user_stream(user_id, organization_id), payload)

  # Live updates are best effort: if Redis is down, messages must still be
  # sent and received, and the browser catches up when it reconnects.
  def broadcast(stream, payload)
    ActionCable.server.broadcast(stream, payload)
  rescue StandardError => e
    Rails.logger.error("[realtime] stream=#{stream} error=#{e.class}: #{e.message}")
  end
end
