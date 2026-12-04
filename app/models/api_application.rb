class ApiApplication < ApplicationRecord
  include Owned

  VALID_STATUSES = %w[active suspended].freeze

  has_many :api_tokens,            dependent: :destroy
  has_many :api_webhooks,          dependent: :destroy
  has_many :webhook_events,        dependent: :destroy

  enum :status, { active: "active", suspended: "suspended" }

  validates :name,   presence: true
  validates :status, inclusion: { in: VALID_STATUSES }
end
