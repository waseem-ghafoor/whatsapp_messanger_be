module Messaging
  # Fills in a conversation's contact name and avatar from the provider
  # (e.g. Messenger, whose webhooks carry only the sender's PSID).
  class FetchContactProfileJob < ApplicationJob
    queue_as :messaging

    retry_on Messaging::TransientError, Messaging::RateLimitedError,
             wait: :polynomially_longer, attempts: 3

    # force: refetch even while the stored profile is fresh (a user asked to
    # refresh it), as long as the channel supports profile lookups at all.
    def perform(conversation_id, force: false)
      conversation = Conversation.find_by(id: conversation_id)
      return unless conversation
      return unless force ? conversation.contact_profile_lookup? : conversation.contact_profile_stale?

      account = conversation.messaging_account
      profile = begin
        account.adapter.fetch_contact_profile(conversation.contact_phone_number)
      rescue Messaging::PermanentError, Messaging::AuthenticationError => e
        # Usually a missing profile permission or a user who blocked the page.
        # Record the attempt so every inbound message doesn't retry it.
        Rails.logger.warn("[messaging.profile] conversation=#{conversation.id} error=#{e.message}")
        nil
      end

      metadata = conversation.metadata.merge("contact_profile_fetched_at" => Time.current.iso8601)
      metadata["contact_avatar_url"] = profile[:avatar_url] if profile&.dig(:avatar_url)

      attrs = { metadata: metadata }
      attrs[:contact_name] = profile[:name] if profile&.dig(:name)
      conversation.update!(attrs)
    end
  end
end
