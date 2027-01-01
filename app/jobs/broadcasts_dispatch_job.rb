# Runs every minute: starts scheduled broadcasts whose time has come.
class BroadcastsDispatchJob < ApplicationJob
  queue_as :default

  def perform
    Broadcast.due.find_each { |broadcast| self.class.start(broadcast) }
  end

  # scheduled → running exactly once, even if two dispatchers race.
  def self.start(broadcast)
    now = Time.current
    started = Broadcast.where(id: broadcast.id, status: "scheduled")
                       .update_all([ "status = 'running', started_at = COALESCE(started_at, ?), updated_at = ?", now, now ])
    BroadcastsSendBatchJob.perform_later(broadcast.id) if started == 1
  end
end
