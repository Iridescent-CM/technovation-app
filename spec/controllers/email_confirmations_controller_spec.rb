# frozen_string_literal: true

require "rails_helper"

RSpec.describe EmailConfirmationsController do
  describe "GET #new when non-admin logins are restricted" do
    around do |example|
      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
      example.run
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end

    it "confirms the email and does not start a session" do
      student = without_non_admin_login_restriction { FactoryBot.create(:student) }
      student.account.update!(email_confirmed_at: nil)
      unconfirmed = UnconfirmedEmailAddress.create!(
        account: student.account,
        email: "confirmed-later@example.com"
      )

      expect {
        get :new, params: {token: unconfirmed.confirmation_token}
      }.to change {
        SecurityEvent.where(event_type: "login.closed", account_id: student.account_id).count
      }.by(1).and not_change {
        SecurityEvent.where(event_type: "login.success", account_id: student.account_id).count
      }

      expect(student.account.reload.email_confirmed_at).to be_present
      expect(UnconfirmedEmailAddress.find_by(id: unconfirmed.id)).to be_nil
      expect(response).to redirect_to(login_path)
      expect(flash[:error]).to eq(I18n.t("controllers.signins.create.closed"))
      expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
    end
  end
end
