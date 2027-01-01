# Everything a signed-in user sees live: their organization's conversations and
# their own notifications. Takes no params, so a client can't ask for another
# organization's stream.
class InboxChannel < ApplicationCable::Channel
  def subscribed
    organization = current_user.current_organization
    return reject unless organization

    stream_from Realtime.organization_stream(organization.id)
    stream_from Realtime.user_stream(current_user.id, organization.id)
  end
end
