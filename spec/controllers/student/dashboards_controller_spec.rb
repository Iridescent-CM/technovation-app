require "rails_helper"

RSpec.describe Student::DashboardsController do
  describe "GET #show" do
    context "when visitors have lat, lng stored in the DB" do
      it "adds the visitor's lat, lng" do
        student = FactoryBot.create(:student, :onboarded)
        sign_in(student)
        cookie =

          expect {
            get :show
          }.to change {
            cookie = controller.get_cookie(CookieNames::IP_GEOLOCATION)
            cookie && cookie["ip_address"]
          }.to(
            request.remote_ip
          ).and change {
            cookie = controller.get_cookie(CookieNames::IP_GEOLOCATION)
            cookie && cookie["coordinates"]
          }.to(
            [student.latitude, student.longitude]
          )
      end
    end

    context "when RESTRICT_NON_ADMIN_LOGINS is enabled" do
      around do |example|
        original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
        example.run
      ensure
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
      end

      it "rejects mailer_token sign-in for a student" do
        student = without_non_admin_login_restriction { FactoryBot.create(:student) }

        expect {
          get :show, params: {mailer_token: student.account.mailer_token}
        }.to change { SecurityEvent.where(event_type: "login.closed").count }.by(1)
          .and not_change { SecurityEvent.where(event_type: "login.success").count }

        expect(response).to redirect_to(login_path)
        expect(flash[:error]).to eq(I18n.t("controllers.signins.create.closed"))
        expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
      end
    end

    it "does not generate certificates when certificates are off" do
      student = FactoryBot.create(:student, :quarterfinalist)

      sign_in(student)

      SeasonToggles.display_scores_off!

      expect {
        get :show
      }.not_to change {
        student.certificates.count
      }
    end
  end
end
