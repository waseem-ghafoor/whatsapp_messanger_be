class SlaPolicy < ApplicationRecord
  belongs_to :organization
  has_many :conversations, dependent: :nullify

  validates :name, presence: true
  validates :first_response_minutes, presence: true, numericality: { greater_than: 0 }
  validates :resolution_minutes, numericality: { greater_than: 0 }, allow_nil: true

  scope :for_org, ->(org) { where(organization: org) }
  scope :active, -> { where(active: true) }

  def owned_by?(org)
    organization_id == org.id
  end
end
