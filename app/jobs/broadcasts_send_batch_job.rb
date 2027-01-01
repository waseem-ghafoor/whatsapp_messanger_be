# Sends one batch of a running broadcast, then re-enqueues itself until every
# recipient has been handed off. The pause between batches keeps a large
# campaign from flooding the messaging queue ahead of 1:1 conversation replies.
class BroadcastsSendBatchJob < ApplicationJob
  queue_as :broadcasts

  BATCH_INTERVAL = 2.seconds

  def perform(broadcast_id)
    broadcast = Broadcast.find_by(id: broadcast_id)
    return unless broadcast&.running?

    self.class.set(wait: BATCH_INTERVAL).perform_later(broadcast_id) if Broadcasts::SendBatch.call(broadcast) == :more
  end
end
