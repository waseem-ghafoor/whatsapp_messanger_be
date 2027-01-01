class ConversationPolicy < ApplicationPolicy
  def index?   = true
  def show?    = owned?
  def create?  = true
  def update?  = owned?
  def destroy? = owned?
  def refresh_profile? = owned?
  def assign? = owned? && !user.viewer?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.for_owner(user.organization)
    end
  end

  private

  def owned?
    record.owned_by?(user.organization)
  end
end
