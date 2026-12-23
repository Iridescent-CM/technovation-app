# frozen_string_literal: true

module NonAdminLoginRestrictionSpecHelper
  def without_non_admin_login_restriction
    original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
    ENV.delete("RESTRICT_NON_ADMIN_LOGINS")
    yield
  ensure
    ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
  end
end

RSpec.configure do |config|
  config.include NonAdminLoginRestrictionSpecHelper
end
