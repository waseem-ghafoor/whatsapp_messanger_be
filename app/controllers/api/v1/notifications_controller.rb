module Api
  module V1
    # The signed-in user's own notifications in their current organization.
    class NotificationsController < Api::V1::BaseController
      def index
        notifications = scope.includes(:message, conversation: :messaging_account)
                             .order(created_at: :desc, id: :desc)
                             .paginate(page: [ page, 1 ].max, per_page: per_page)

        render_success(data: notifications.map { |n| Notifications::Serializer.call(n) },
                       meta: meta_attributes(notifications).merge(unread_count: scope.unread.count))
      end

      def read
        notification = scope.find(params[:id])
        Notification.mark_read!(current_user, current_organization, id: notification.id)
        render_unread_count
      end

      def read_all
        Notification.mark_read!(current_user, current_organization, all: true)
        render_unread_count
      end

      private

      def scope
        Notification.for_bell(current_user, current_organization)
      end

      def render_unread_count
        render_success(data: { unread_count: scope.unread.count })
      end
    end
  end
end
