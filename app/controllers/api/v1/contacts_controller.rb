module Api
  module V1
    class ContactsController < Api::V1::BaseController
      before_action :set_contact, only: %i[show update destroy]

      def index
        contacts = policy_scope(Contact).for_org(current_organization)
        contacts = contacts.search_by_name_or_phone(params[:q]) if params[:q].present?
        contacts = contacts.where(opted_in: ActiveModel::Type::Boolean.new.cast(params[:opted_in])) if params[:opted_in].present?
        contacts = contacts.order(created_at: :desc).paginate(page: page, per_page: per_page)

        render_success(
          data: contacts.map { |c| serialize(c) },
          meta: meta_attributes(contacts)
        )
      end

      def show
        render_success(data: serialize(@contact, full: true))
      end

      def create
        contact = current_organization.contacts.build(contact_params)
        authorize contact
        contact.save!
        render_success(data: serialize(contact), status: :created)
      end

      def update
        @contact.update!(contact_params)
        render_success(data: serialize(@contact))
      end

      def destroy
        @contact.destroy!
        render_success(data: { id: @contact.id })
      end

      private

      def set_contact
        @contact = policy_scope(Contact).find(params[:id])
        authorize @contact
      end

      def contact_params
        params.require(:contact).permit(:name, :phone_number, :email, :notes, :opted_in, tags: [], custom_fields: {})
      end

      def serialize(contact, full: false)
        base = {
          id:           contact.id,
          name:         contact.name,
          phone_number: contact.phone_number,
          email:        contact.email,
          opted_in:     contact.opted_in,
          tags:         contact.tags,
          created_at:   contact.created_at
        }
        return base unless full

        base.merge(
          notes:         contact.notes,
          custom_fields: contact.custom_fields,
          opted_out_at:  contact.opted_out_at,
          labels:        contact.labels.map { |l| serialize_label(l) },
          conversations: contact.conversations.order(last_message_at: :desc).limit(5).map { |c|
            { id: c.id, status: c.status, last_message_at: c.last_message_at }
          }
        )
      end
    end
  end
end
