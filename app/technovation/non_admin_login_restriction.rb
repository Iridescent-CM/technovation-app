module NonAdminLoginRestriction
  TRUTHY = %w[true 1 on yes].freeze

  def self.enabled?
    TRUTHY.include?(ENV["RESTRICT_NON_ADMIN_LOGINS"].to_s.strip.downcase)
  end

  def self.allowed?(account)
    !enabled? || (account&.admin? && !account.deactivated?)
  end
end
