ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"
require "mocha/minitest"

WebMock.disable_net_connect!(allow_localhost: true)

Dir[File.join(__dir__, "support", "**", "*.rb")].each { |f| require f }

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    include AuthHelpers
    include JsonHelpers
    include ActiveJob::TestHelper
  end
end

module ActionDispatch
  class IntegrationTest
    include AuthHelpers
    include JsonHelpers
    include ActiveJob::TestHelper
  end
end
