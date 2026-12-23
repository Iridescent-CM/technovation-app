# frozen_string_literal: true

require "rails_helper"

RSpec.describe PasswordsController do
  describe "POST #create" do
    it "records a password.reset security event" do
      account = FactoryBot.create(:account)
      account.enable_password_reset!

      expect {
        post :create, params: {
          password: {
            token: account.password_reset_token,
            password: "NewSecret123",
            password_confirmation: "NewSecret123"
          }
        }
      }.to change { SecurityEvent.where(event_type: "password.reset", account_id: account.id).count }.by(1)
    end

    context "when RESTRICT_NON_ADMIN_LOGINS is enabled" do
      around do |example|
        original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
        example.run
      ensure
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
      end

      it "resets the password but rejects sign-in for a non-admin" do
        student = without_non_admin_login_restriction { FactoryBot.create(:student) }
        account = student.account
        account.enable_password_reset!
        new_password = "NewSecret123"

        expect {
          post :create, params: {
            password: {
              token: account.password_reset_token,
              password: new_password,
              password_confirmation: new_password
            }
          }
        }.to change { SecurityEvent.where(event_type: "password.reset", account_id: account.id).count }.by(1)
          .and change { SecurityEvent.where(event_type: "login.closed", account_id: account.id).count }.by(1)
          .and not_change { SecurityEvent.where(event_type: "login.success").count }

        expect(account.reload.authenticate(new_password)).to be_truthy
        expect(response).to redirect_to(login_path)
        expect(flash[:error]).to eq(I18n.t("controllers.signins.create.closed"))
        expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
      end

      it "resets the password but rejects sign-in for a deactivated admin" do
        admin = FactoryBot.create(:admin)
        account = admin.account
        account.update!(deactivated_at: Time.current)
        account.enable_password_reset!
        new_password = PasswordHelpers::VALID_ADMIN_PASSWORD

        expect {
          post :create, params: {
            password: {
              token: account.password_reset_token,
              password: new_password,
              password_confirmation: new_password
            }
          }
        }.to change { SecurityEvent.where(event_type: "login.closed", account_id: account.id).count }.by(1)
          .and not_change { SecurityEvent.where(event_type: "login.success").count }

        expect(account.reload.authenticate(new_password)).to be_truthy
        expect(response).to redirect_to(login_path)
        expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
      end
    end
  end
end
