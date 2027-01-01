module ApplicationCable
  # Browsers can't send auth headers on a WebSocket, so the client first gets a
  # short-lived signed token from POST /api/v1/cable_token and passes it here.
  # The long-lived API credentials never appear in a URL.
  class Connection < ActionCable::Connection::Base
    TOKEN_PURPOSE = :cable
    TOKEN_TTL     = 1.minute

    identified_by :current_user

    def self.token_for(user)
      user.signed_id(purpose: TOKEN_PURPOSE, expires_in: TOKEN_TTL)
    end

    def connect
      self.current_user = User.find_signed(request.params[:token], purpose: TOKEN_PURPOSE) ||
                          reject_unauthorized_connection
    end
  end
end
