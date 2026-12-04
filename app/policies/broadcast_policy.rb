class BroadcastPolicy < ApplicationPolicy
  def index?   = true
  def show?    = owned?
  def create?  = !viewer?
  def update?  = !viewer? && owned? && record.draft?
  def destroy? = !viewer? && owned? && (record.draft? || record.cancelled?)
  def launch?  = !viewer? && owned? && record.draft?
  def cancel?  = !viewer? && owned? && %w[draft scheduled].include?(record.status)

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
