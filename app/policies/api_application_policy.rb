class ApiApplicationPolicy < ApplicationPolicy
  def index?   = true
  def create?  = user.admin?    # owners + admins only; members cannot create apps
  def show?    = owned?
  def update?  = owned? && user.admin?
  def destroy? = owned? && user.admin?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.for_owner(user.organization)
    end
  end
end
