class InternalNote < ApplicationRecord
  belongs_to :conversation
  belongs_to :user

  validates :body, presence: true

  scope :for_conversation, ->(conv) { where(conversation: conv).order(created_at: :asc) }
end
