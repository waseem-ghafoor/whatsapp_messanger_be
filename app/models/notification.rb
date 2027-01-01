# An entry in one user's notification bell.
class Notification < ApplicationRecord
  belongs_to :organization
  belongs_to :user
  belongs_to :conversation
  belongs_to :message

  enum :kind, { message_received: "message_received" }

  scope :unread, -> { where(read_at: nil) }
  scope :for_bell, ->(user, organization) { where(user: user, organization: organization) }

  # Marks everything in the given scope read and tells the user's open tabs.
  # `target` says what was read: { all: true }, { conversation_id: } or { id: }.
  def self.mark_read!(user, organization, **target)
    scope = for_bell(user, organization).unread
    scope = scope.where(target) unless target[:all]
    return if scope.update_all(read_at: Time.current, updated_at: Time.current).zero?

    Realtime.to_user(user.id, organization.id, type: "notifications.read", **target,
                     unread_count: for_bell(user, organization).unread.count)
  end
end
