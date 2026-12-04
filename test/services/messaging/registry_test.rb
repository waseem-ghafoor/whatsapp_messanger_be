require "test_helper"

class Messaging::RegistryTest < ActiveSupport::TestCase
  setup do
    @original_providers = Messaging::Registry.providers.dup
  end

  teardown do
    Messaging::Registry.providers.replace(@original_providers)
  end

  test "raises UnknownProviderError for an unknown provider" do
    assert_raises(Messaging::UnknownProviderError) { Messaging::Registry.for("nope") }
  end

  test "returns an adapter instance for a registered provider" do
    stub_adapter = Class.new(Messaging::Providers::BaseAdapter)
    Messaging::Registry.register("test_provider", stub_adapter)

    adapter = Messaging::Registry.for("test_provider")
    assert_instance_of stub_adapter, adapter
  end

  test "providers returns the registered keys" do
    stub_adapter = Class.new(Messaging::Providers::BaseAdapter)
    Messaging::Registry.register("test_p2", stub_adapter)

    assert_includes Messaging::Registry.providers, "test_p2"
  end
end
