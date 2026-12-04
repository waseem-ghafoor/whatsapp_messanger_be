class WebhookEvent < ApplicationRecord
  self.ignored_columns = %w[]

  belongs_to :api_application
  has_many   :api_webhook_deliveries, dependent: :destroy

  validates :event_type,    presence: true
  validates :resource_type, presence: true
  validates :payload,       presence: true
end
