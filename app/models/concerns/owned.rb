module Owned
  extend ActiveSupport::Concern

  included do
    # creator audit — kept for history / attribution; NOT the tenancy key.
    belongs_to :user

    # tenancy key — all scope and isolation checks use this column.
    belongs_to :organization

    scope :for_owner, ->(org) { where(organization: org) }
  end

  # Returns true when this record belongs to the given Organization.
  def owned_by?(org)
    organization_id == org&.id
  end
end
