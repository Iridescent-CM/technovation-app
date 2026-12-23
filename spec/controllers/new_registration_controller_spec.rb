require "rails_helper"

RSpec.describe NewRegistrationController do
  describe "POST #create" do
    context "when registering as a chapter ambassador" do
      let(:registration_invite) {
        UserInvitation.create!(
          profile_type: :chapter_ambassador,
          email: "chapter_ambassador_invite@example.com",
          chapter_id: chapter.id
        )
      }
      let(:chapter) { FactoryBot.create(:chapter) }

      before do
        SeasonToggles.registration_closed!

        post :create, params: {
          profileType: "chapter_ambassador",
          inviteCode: registration_invite.admin_permission_token,
          new_registration: {
            email: "sjones@example.com",
            firstName: "Sylvia",
            lastName: "Jones",
            gender: "Female",
            meetsMinimumAgeRequirement: true,
            chapterAmbassadorOrganizationCompanyName: "Museum of Natural History",
            chapterAmbassadorJobTitle: "Curator",
            chapterAmbassadorBio: "We live inside a treehouse at the center of the museum, we have been protecting the museum's secrets for generations. We making sure that everyone is safe and happy – without the outside world learning about the museum's secrets.",
            dataTermsAgreedTo: true,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }
      end

      it "assigns the chapter from the invite to the newly created chapter ambassador" do
        expect(ChapterAmbassadorProfile.last.account.current_chapter.id).to eq(registration_invite.chapter_id)
      end

      it "updates the invitation to a registered status" do
        expect(registration_invite.reload.registered?).to eq(true)
      end
    end

    context "when RESTRICT_NON_ADMIN_LOGINS is enabled for a chapter ambassador invite" do
      around do |example|
        original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
        example.run
      ensure
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
      end

      let(:chapter) { FactoryBot.create(:chapter) }
      let(:registration_invite) {
        UserInvitation.create!(
          profile_type: :chapter_ambassador,
          email: "chapter_ambassador_invite@example.com",
          chapter_id: chapter.id
        )
      }

      let(:create_params) do
        {
          profileType: "chapter_ambassador",
          inviteCode: registration_invite.admin_permission_token,
          new_registration: {
            email: "sjones@example.com",
            firstName: "Sylvia",
            lastName: "Jones",
            gender: "Female",
            meetsMinimumAgeRequirement: true,
            chapterAmbassadorOrganizationCompanyName: "Museum of Natural History",
            chapterAmbassadorJobTitle: "Curator",
            chapterAmbassadorBio: "We live inside a treehouse at the center of the museum, we have been protecting the museum's secrets for generations. We making sure that everyone is safe and happy – without the outside world learning about the museum's secrets.",
            dataTermsAgreedTo: true,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }
      end

      before { SeasonToggles.registration_closed! }

      it "rejects registration" do
        expect {
          post :create, params: create_params
        }.to not_change { Account.count }
          .and not_change { ChapterAmbassadorProfile.count }

        body = JSON.parse(response.body)
        expect(response).to have_http_status(:unprocessable_entity)
        expect(body["full_error_messages"]).to include(I18n.t("controllers.signins.create.closed"))
        expect(registration_invite.reload.registered?).to eq(false)
      end
    end

    context "when registering as a club ambassador" do
      let(:registration_invite) {
        UserInvitation.create!(
          profile_type: :club_ambassador,
          email: "club_ambassador_invite@example.com",
          club_id: club.id
        )
      }
      let(:club) { FactoryBot.create(:club) }

      before do
        SeasonToggles.registration_closed!

        post :create, params: {
          profileType: "club_ambassador",
          inviteCode: registration_invite.admin_permission_token,
          new_registration: {
            email: "jjones@example.com",
            firstName: "Jones",
            lastName: "Jones",
            gender: "Female",
            meetsMinimumAgeRequirement: true,
            clubAmbassadorJobTitle: "Chef",
            dataTermsAgreedTo: true,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }
      end

      it "assigns the club from the invite to the newly created club ambassador" do
        expect(ClubAmbassadorProfile.last.account.current_club.id).to eq(registration_invite.club_id)
      end

      it "updates the invitation to a registered status" do
        expect(registration_invite.reload.registered?).to eq(true)
      end
    end
  end

  describe "GET #show" do
    context "when RESTRICT_NON_ADMIN_LOGINS is enabled" do
      around do |example|
        original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
        example.run
      ensure
        ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
      end

      it "redirects to login with the closed flash" do
        chapter = FactoryBot.create(:chapter)
        registration_invite = UserInvitation.create!(
          profile_type: :chapter_ambassador,
          email: "chapter_ambassador_invite@example.com",
          chapter_id: chapter.id
        )

        get :show, params: {invite_code: registration_invite.admin_permission_token}

        expect(response).to redirect_to(login_path)
        expect(flash[:error]).to eq(I18n.t("controllers.signins.create.closed"))
      end
    end
  end
end
