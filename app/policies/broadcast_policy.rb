class BroadcastPolicy < ApplicationPolicy
  def index?   = true
  def show?    = owned?
  def create?  = !viewer?
  def update?  = !viewer? && owned? && record.draft?
  def destroy? = !viewer? && owned? && (record.draft? || record.cancelled? || record.completed?)
  def launch?  = !viewer? && owned? && record.draft?
  def pause?   = !viewer? && owned? && (record.running? || record.scheduled?)
  def resume?  = !viewer? && owned? && record.paused?
  def cancel?  = !viewer? && owned? && %w[draft scheduled running paused].include?(record.status)
  def preview? = owned?
  def audience_preview? = true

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
