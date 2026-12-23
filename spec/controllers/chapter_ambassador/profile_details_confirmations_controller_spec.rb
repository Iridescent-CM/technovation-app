# frozen_string_literal: true

require "rails_helper"

RSpec.describe ChapterAmbassador::ProfileDetailsConfirmationsController do
  describe "when non-admin logins are restricted" do
    around do |example|
      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
      example.run
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end

    it "rejects create before an account is saved" do
      expect {
        post :create, params: {
          chapter_ambassador_profile: {bio: "Unused signup"}
        }
      }.not_to change(Account, :count)

      expect(response).to redirect_to(login_path)
      expect(flash[:error]).to eq(I18n.t("controllers.signins.create.closed"))
    end

    it "rejects update before loading a profile" do
      profile = without_non_admin_login_restriction {
        FactoryBot.create(:chapter_ambassador)
      }

      expect {
        patch :update, params: {
          chapter_ambassador_profile: {
            id: profile.id,
            account_attributes: {id: profile.account_id, email: "taken-over@example.com"}
          }
        }
      }.not_to change { profile.account.reload.email }

      expect(response).to redirect_to(login_path)
    end
  end
end
