class CannedResponsePolicy < ApplicationPolicy
  def index?   = true
  def show?    = owned?
  def create?  = !viewer?
  def update?  = !viewer? && owned?
  def destroy? = !viewer? && owned?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.for_org(user.organization)
    end
  end

  private

  def viewer?
    user.viewer?
  end
end
