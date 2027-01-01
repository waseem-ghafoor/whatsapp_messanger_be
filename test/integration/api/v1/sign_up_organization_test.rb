require "test_helper"
require Rails.root.join("db/migrate/20270102000001_create_missing_personal_organizations")

class Api::V1::SignUpOrganizationTest < ActionDispatch::IntegrationTest
  test "email sign-up gives the user an organization they own" do
    Recaptcha::ScoreVerifier.stubs(:passed?).returns(true)

    assert_difference [ "User.count", "Organization.count", "Membership.count" ], 1 do
      post "/api/v1/users", params: { first_name: "New", last_name: "Customer", email: "new@example.com",
                                      password: "a-long-password-1", password_confirmation: "a-long-password-1" }
    end
    assert_response :success
    assert_owns_personal_organization User.find_by!(email: "new@example.com")
  end

  test "a rejected email sign-up leaves no organization behind" do
    Recaptcha::ScoreVerifier.stubs(:passed?).returns(true)

    assert_no_difference [ "User.count", "Organization.count" ] do
      post "/api/v1/users", params: { first_name: "New", email: users(:owner).email,
                                      password: "a-long-password-1", password_confirmation: "a-long-password-1" }
    end
    assert_response :unprocessable_entity
  end

  test "Google sign-up gives an organization once and the organization page loads" do
    Users::GoogleIdTokenVerifier.stubs(:call).returns("email" => "google@example.com", "given_name" => "Gina")

    assert_difference "Organization.count", 1 do
      2.times { post "/api/v1/auth/google", params: { credential: "token" } }
    end
    assert_response :success
    user = User.find_by!(email: "google@example.com")
    assert_owns_personal_organization user

    get "/api/v1/organization", headers: auth_headers_for(user)
    assert_response :success
    get "/api/v1/organization/members", headers: auth_headers_for(user)
    assert_response :success
  end

  test "the migration repairs only users without a membership" do
    user = User.create!(first_name: "Old", email: "old@example.com", password: "a-long-password-1")
    missing = User.where.missing(:memberships).count

    migration = CreateMissingPersonalOrganizations.new
    assert_difference [ "Organization.count", "Membership.count" ], missing do
      2.times { ActiveRecord::Migration.suppress_messages { migration.up } }
    end
    assert_owns_personal_organization user
  end

  private

  def assert_owns_personal_organization(user)
    membership = user.memberships.reload.sole
    assert_equal "owner", membership.role
    assert membership.organization.personal?
  end
end
