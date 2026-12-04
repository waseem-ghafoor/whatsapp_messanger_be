module Paginatable
  extend ActiveSupport::Concern

  private

  def page
    params.fetch(:page, 1).to_i
  end

  def per_page
    value = params.fetch(:per_page, 25).to_i
    value = 25 if value <= 0
    [ value, 100 ].min
  end

  def meta_attributes(collection)
    {
      current_page:  collection.current_page,
      per_page:      collection.per_page,
      total_entries: collection.total_entries,
      total_pages:   collection.total_pages
    }
  end

  def render_success(data: {}, message: "Action completed successfully.", status: :ok, meta: nil)
    payload = { success: true, message: message, data: data }
    payload[:meta] = meta if meta
    render json: payload, status: status
  end
end
