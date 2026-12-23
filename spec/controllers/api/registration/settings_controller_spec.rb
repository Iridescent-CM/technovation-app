# frozen_string_literal: true

require "rails_helper"

RSpec.describe Api::Registration::SettingsController do
  describe "GET #index" do
    it "reports every profile type closed when non-admin logins are restricted" do
      allow(SeasonToggles).to receive(:student_registration_open?).and_return(true)
      allow(SeasonToggles).to receive(:mentor_registration_open?).and_return(true)
      allow(SeasonToggles).to receive(:judge_registration_open?).and_return(true)

      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"

      get :index, params: {invite_code: "anything"}

      body = JSON.parse(response.body)
      expect(body).to include(
        "isStudentRegistrationOpen" => false,
        "isParentRegistrationOpen" => false,
        "isMentorRegistrationOpen" => false,
        "isJudgeRegistrationOpen" => false,
        "isChapterAmbassadorRegistrationOpen" => false,
        "isClubAmbassadorRegistrationOpen" => false,
        "invitedRegistrationProfileType" => "",
        "successMessage" => "",
        "errorMessage" => I18n.t("controllers.signins.create.closed")
      )
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end
  end
end
