require "rails_helper"

RSpec.describe ApplicationController, type: :controller do
  controller(ApplicationController) do
    def index
      render plain: needs_filestack?.to_s
    end
  end

  describe "#needs_filestack?" do
    it "is false until Filestack upload UI opts in" do
      get :index

      expect(response.body).to eq("false")
    end

    it "is true after needs_filestack!" do
      controller.needs_filestack!

      get :index

      expect(response.body).to eq("true")
    end
  end

  describe "reject_restricted_non_admin_session" do
    around do |example|
      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
      example.run
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end

    let(:closed_flash) { I18n.t("controllers.signins.create.closed") }

    it "redirects a signed-in student and clears the auth cookie" do
      student = without_non_admin_login_restriction { FactoryBot.create(:student) }
      sign_in(student)

      expect {
        get :index
      }.to change {
        SecurityEvent.where(event_type: "login.closed", account_id: student.account_id).count
      }.by(1)

      expect(response).to redirect_to(login_path)
      expect(flash[:error]).to eq(closed_flash)
      expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
    end

    it "allows a signed-in admin" do
      admin = FactoryBot.create(:admin)
      sign_in(admin)

      get :index

      expect(response).to be_successful
      expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to eq(admin.account.auth_token)
    end

    it "allows an unauthenticated request" do
      get :index

      expect(response).to be_successful
    end

    it "allows a student session cookie when an admin auth cookie is present" do
      admin = without_non_admin_login_restriction { FactoryBot.create(:admin) }
      student = without_non_admin_login_restriction { FactoryBot.create(:student) }
      student.account.regenerate_session_token
      sign_in(admin)
      controller.set_cookie(CookieNames::SESSION_TOKEN, student.account.session_token)

      get :index

      expect(response).to be_successful
      expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to eq(admin.account.auth_token)
      expect(controller.get_cookie(CookieNames::SESSION_TOKEN)).to eq(student.account.session_token)
    end

    it "rejects impersonation metadata without an active admin auth cookie" do
      admin = without_non_admin_login_restriction { FactoryBot.create(:admin) }
      student = without_non_admin_login_restriction { FactoryBot.create(:student) }
      student.account.regenerate_session_token
      sign_in(student)
      controller.set_cookie(CookieNames::SESSION_TOKEN, student.account.session_token)
      session[:admin_account_id_performing_impersonation] = admin.account_id

      get :index

      expect(response).to redirect_to(login_path)
      expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
      expect(controller.get_cookie(CookieNames::SESSION_TOKEN)).to be_blank
    end

    it "rejects a deactivated admin auth cookie with a student session cookie" do
      admin = without_non_admin_login_restriction { FactoryBot.create(:admin) }
      student = without_non_admin_login_restriction { FactoryBot.create(:student) }
      admin.account.update!(deactivated_at: Time.current)
      student.account.regenerate_session_token
      sign_in(admin)
      controller.set_cookie(CookieNames::SESSION_TOKEN, student.account.session_token)

      get :index

      expect(response).to redirect_to(login_path)
      expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
      expect(controller.get_cookie(CookieNames::SESSION_TOKEN)).to be_blank
    end

    it "rejects a deactivated admin without a session cookie" do
      admin = FactoryBot.create(:admin)
      admin.account.update!(deactivated_at: Time.current)
      sign_in(admin)

      get :index

      expect(response).to redirect_to(login_path)
      expect(flash[:error]).to eq(closed_flash)
      expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
    end

    it "allows an invited admin" do
      admin = FactoryBot.create(:admin, :inviting)
      sign_in(admin)

      get :index

      expect(response).to be_successful
    end
  end
end
