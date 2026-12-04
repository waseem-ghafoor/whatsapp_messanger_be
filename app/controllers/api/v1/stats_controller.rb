module Api
  module V1
    class StatsController < Api::V1::BaseController
      def show
        org = current_organization

        conversation_counts = Conversation.for_owner(org).group(:status).count
        total_unread        = Conversation.for_owner(org).sum(:unread_count)

        account_counts = MessagingAccount.for_owner(org).group(:status).count

        since = 7.days.ago.beginning_of_day

        daily_conversations = Conversation.for_owner(org)
          .where(conversations: { created_at: since.. })
          .group("DATE(conversations.created_at)")
          .count

        daily_messages = Message
          .joins(:messaging_account)
          .where(messaging_accounts: { organization: org })
          .where(messages: { created_at: since.. })
          .group("DATE(messages.created_at)", "messages.direction")
          .count

        days = (6.downto(0)).map { |i| Date.current - i.days }

        conversations_series = days.map do |d|
          { date: d.strftime("%b %-d"), count: daily_conversations[d].to_i }
        end

        messages_series = days.map do |d|
          {
            date:     d.strftime("%b %-d"),
            inbound:  daily_messages[[d, "inbound"]].to_i,
            outbound: daily_messages[[d, "outbound"]].to_i
          }
        end

        render_success(data: {
          conversations: {
            open:     conversation_counts["open"].to_i,
            pending:  conversation_counts["pending"].to_i,
            resolved: conversation_counts["resolved"].to_i,
            snoozed:  conversation_counts["snoozed"].to_i,
            archived: conversation_counts["archived"].to_i,
            total:    conversation_counts.values.sum
          },
          unread_count: total_unread,
          accounts: {
            connected:    account_counts["connected"].to_i,
            disconnected: account_counts["disconnected"].to_i,
            total:        MessagingAccount.for_owner(org).count
          },
          charts: {
            conversations_per_day: conversations_series,
            messages_per_day:      messages_series
          }
        })
      end
    end
  end
end
