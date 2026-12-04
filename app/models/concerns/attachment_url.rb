module AttachmentUrl
  extend ActiveSupport::Concern

  included do
    include Rails.application.routes.url_helpers
  end

  private

  # ActiveStorage's own route helpers need a host — there's no request
  # object to infer one from when this runs outside a controller (e.g. from
  # a background job or, as here, from inside a serializer building a
  # signed blob URL). Every model that attaches a file shares this.
  def backend_host
    ENV.fetch("BACKEND_URL", "http://localhost:3000")
  end
end
