require "test_helper"

module ApplicationCable
  class ConnectionTest < ActionCable::Connection::TestCase
    test "connects with a token issued for the user" do
      connect params: { token: Connection.token_for(users(:owner)) }
      assert_equal users(:owner), connection.current_user
    end

    test "rejects a missing, forged, expired or other-purpose token" do
      expired = Connection.token_for(users(:owner))
      other   = users(:owner).signed_id(purpose: :something_else)

      assert_reject_connection { connect }
      assert_reject_connection { connect params: { token: "forged" } }
      assert_reject_connection { connect params: { token: other } }
      travel Connection::TOKEN_TTL + 1.second do
        assert_reject_connection { connect params: { token: expired } }
      end
    end
  end
end
