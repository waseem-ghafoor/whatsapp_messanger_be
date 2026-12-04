class RoutingRule < ApplicationRecord
  belongs_to :organization

  validates :name, presence: true
  validates :conditions, presence: true
  validates :action, presence: true
  validates :priority, numericality: { greater_than_or_equal_to: 0 }

  scope :for_org, ->(org) { where(organization: org) }
  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(priority: :asc, created_at: :asc) }

  def owned_by?(org)
    organization_id == org.id
  end
end
