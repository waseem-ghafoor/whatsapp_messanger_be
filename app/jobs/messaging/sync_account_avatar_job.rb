module Messaging
  # Copies a connected account's own profile picture (Facebook Page picture,
  # Instagram profile photo, WhatsApp business profile photo) into Active
  # Storage, so the app can show it after Meta's signed CDN URL expires.
  # Enqueued by each Meta adapter after a successful connection check.
  # Best-effort: a missing or unreachable picture leaves the current avatar.
  class SyncAccountAvatarJob < ApplicationJob
    queue_as :messaging

    retry_on Messaging::TransientError, wait: :polynomially_longer, attempts: 3
    discard_on Messaging::Error

    def perform(account_id)
      account = MessagingAccount.find_by(id: account_id)
      return unless account&.connected?

      attachable = AvatarDownloader.call(account.adapter.profile_picture_url, basename: "account_#{account.id}")
      account.avatar.attach(attachable) if attachable
    end
  end
end
