# frozen_string_literal: true

require "rails_helper"

RSpec.describe NonAdminLoginRestriction do
  describe ".enabled?" do
    around do |example|
      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      example.run
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end

    it "is false when the env var is unset" do
      ENV.delete("RESTRICT_NON_ADMIN_LOGINS")

      expect(described_class.enabled?).to eq(false)
    end

    ["true", "1", "on", "yes", "TRUE", "Yes", " true ", "true ", " yes"].each do |value|
      it "is true when RESTRICT_NON_ADMIN_LOGINS is #{value.inspect}" do
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = value

        expect(described_class.enabled?).to eq(true)
      end
    end

    ["false", "", "no", "False", " false "].each do |value|
      it "is false when RESTRICT_NON_ADMIN_LOGINS is #{value.inspect}" do
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = value

        expect(described_class.enabled?).to eq(false)
      end
    end
  end

  describe ".allowed?" do
    around do |example|
      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
      example.run
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end

    it "is true for a student when restriction is off" do
      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = nil
      student = FactoryBot.create(:student)

      expect(described_class.allowed?(student.account)).to eq(true)
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end

    it "is false for a student when restriction is on" do
      student = without_non_admin_login_restriction { FactoryBot.create(:student) }

      expect(described_class.allowed?(student.account)).to eq(false)
    end

    it "is true for an admin when restriction is on" do
      admin = without_non_admin_login_restriction { FactoryBot.create(:admin) }

      expect(described_class.allowed?(admin.account)).to eq(true)
    end

    it "is false for a deactivated admin when restriction is on" do
      admin = without_non_admin_login_restriction { FactoryBot.create(:admin) }
      admin.account.update!(deactivated_at: Time.current)

      expect(described_class.allowed?(admin.account)).to eq(false)
    end
  end
end
