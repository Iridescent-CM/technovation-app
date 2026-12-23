require "rails_helper"

RSpec.describe SigninsController do
  describe "POST #create" do
    it "records the account's login time" do
      student = FactoryBot.create(:student)

      time = Time.new(2009, 1, 20, 9, 0, 0)

      Timecop.freeze(time) do
        post :create, params: {
          account: {
            email: student.email,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }

        expect(student.reload.last_logged_in_at.to_i).to eq(time.to_i)
      end
    end

    it "is case-insenstive for email" do
      FactoryBot.create(
        :student,
        account: FactoryBot.create(
          :account,
          email: "CapiTalLettERS@gmail.com"
        )
      )

      post :create, params: {
        account: {
          email: "capitalletters@gmail.com",
          password: PasswordHelpers::VALID_PASSWORD
        }
      }

      expect(response).to redirect_to(student_dashboard_path)
    end

    it "ignores dots" do
      FactoryBot.create(
        :student,
        account: FactoryBot.create(
          :account,
          email: "dots.ignored@gmail.com"
        )
      )

      post :create, params: {
        account: {
          email: "dotsigno.red@gmail.com",
          password: PasswordHelpers::VALID_PASSWORD
        }
      }

      expect(response).to redirect_to(student_dashboard_path)
    end

    it "increments failed attempts for a wrong password and shows attempts remaining" do
      student = FactoryBot.create(:student)

      expect {
        post :create, params: {
          account: {
            email: student.email,
            password: "wrong-password"
          }
        }
      }.to change { student.account.reload.failed_attempts }.by(1)
        .and change { SecurityEvent.where(event_type: "login.failure").count }.by(1)

      remaining = Account::MAX_FAILED_ATTEMPTS - student.account.failed_attempts
      expect(response).to render_template(:new)
      expect(flash.now[:error]).to eq(
        I18n.t("controllers.signins.create.error_with_attempts", count: remaining)
      )
      expect(assigns(:highlight_password_reset)).to be(true)
      expect(assigns(:signin)).to be_a_new(Account)
      expect(assigns(:signin).email).to eq(student.email)
    end

    it "does not increment failed attempts for an unknown email" do
      expect {
        post :create, params: {
          account: {
            email: "unknown@example.com",
            password: "wrong-password"
          }
        }
      }.to change { SecurityEvent.where(event_type: "login.failure", account_id: nil).count }.by(1)

      expect(response).to render_template(:new)
      expect(flash.now[:error]).to eq(I18n.t("controllers.signins.create.error"))
      expect(assigns(:highlight_password_reset)).to be_falsey
    end

    it "does not increment failed attempts for a blank password" do
      student = FactoryBot.create(:student)

      expect {
        post :create, params: {
          account: {
            email: student.email,
            password: ""
          }
        }
      }.not_to change { student.account.reload.failed_attempts }

      expect(response).to render_template(:new)
      expect(flash.now[:error]).to eq(I18n.t("controllers.signins.create.error"))
    end

    it "locks the account after too many failed attempts and stays on sign-in" do
      student = FactoryBot.create(:student)
      student.account.update!(failed_attempts: Account::MAX_FAILED_ATTEMPTS - 1)

      expect {
        post :create, params: {
          account: {
            email: student.email,
            password: "wrong-password"
          }
        }
      }.to change { SecurityEvent.where(event_type: "login.lockout").count }.by(1)

      expect(student.account.reload.locked?).to be(true)
      expect(response).to render_template(:new)
      expect(flash.now[:error]).to eq(I18n.t("controllers.signins.create.locked"))
      expect(assigns(:highlight_password_reset)).to be(true)
      expect(assigns(:signin)).to be_a_new(Account)
    end

    it "rejects sign-in for a locked account and renders a new Account form" do
      student = FactoryBot.create(:student)
      student.account.update!(
        failed_attempts: Account::MAX_FAILED_ATTEMPTS,
        locked_at: 5.minutes.ago
      )

      post :create, params: {
        account: {
          email: student.email,
          password: PasswordHelpers::VALID_PASSWORD
        }
      }

      expect(response).to render_template(:new)
      expect(flash.now[:error]).to eq(I18n.t("controllers.signins.create.locked"))
      expect(student.account.reload.failed_attempts).to eq(Account::MAX_FAILED_ATTEMPTS)
      expect(assigns(:signin)).to be_a_new(Account)
      expect(assigns(:signin).email).to eq(student.email)
      expect(assigns(:highlight_password_reset)).to be(true)
    end

    it "rejects sign-in for a deactivated account without burning attempts" do
      admin = FactoryBot.create(:admin)
      admin.account.update!(deactivated_at: Time.current, failed_attempts: 0)

      expect {
        post :create, params: {
          account: {
            email: admin.email,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }
      }.not_to change { admin.account.reload.failed_attempts }

      expect(response).to render_template(:new)
      expect(flash.now[:error]).to eq(I18n.t("controllers.signins.create.deactivated"))
      expect(assigns(:signin)).to be_a_new(Account)
    end

    it "resets failed attempts after a successful sign-in" do
      student = FactoryBot.create(:student)
      student.account.update!(failed_attempts: 3, locked_at: nil)

      expect {
        post :create, params: {
          account: {
            email: student.email,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }
      }.to change { SecurityEvent.where(event_type: "login.success").count }.by(1)
        .and change { student.account.reload.failed_attempts }.to(0)

      expect(student.account.reload.locked_at).to be_nil
    end

    it "records a logout security event" do
      student = FactoryBot.create(:student)
      sign_in(student)

      expect {
        delete :destroy
      }.to change { SecurityEvent.where(event_type: "logout").count }.by(1)
    end

    context "REDIRECTED_FROM cookie" do
      it "ignores a stale JSON redirect and routes to the judge dashboard" do
        judge = FactoryBot.create(:judge)
        controller.set_cookie(CookieNames::REDIRECTED_FROM, "/judge/scores.json")

        post :create, params: {
          account: {
            email: judge.account.email,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }

        expect(response).to redirect_to(judge_dashboard_path)
      end

      it "honours a valid HTML redirect after login" do
        student = FactoryBot.create(:student)
        controller.set_cookie(CookieNames::REDIRECTED_FROM, "/student/teams/1")

        post :create, params: {
          account: {
            email: student.email,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }

        expect(response).to redirect_to("/student/teams/1")
      end
    end

    it "sends parent emails for past students registering again" do
      student = FactoryBot.create(
        :onboarded_student,
        parent_guardian_email: "parent2@parent2.com",
        account: FactoryBot.create(
          :account,
          password: PasswordHelpers::VALID_PASSWORD
        )
      )

      student.account.update(seasons: [Season.current.year - 1])
      student.parental_consent.update(seasons: [Season.current.year - 1])

      ActionMailer::Base.deliveries.clear

      post :create, params: {
        account: {
          email: student.email,
          password: PasswordHelpers::VALID_PASSWORD
        }
      }

      mail = ActionMailer::Base.deliveries.last
      expect(mail).to be_present, "no parent permission email sent"
      expect(mail.to).to eq(["parent2@parent2.com"])
      expect(mail.subject).to include("Your daughter needs permission")

      delete :destroy

      ActionMailer::Base.deliveries.clear

      post :create, params: {account: {email: student.email, password: student.password}}

      expect(ActionMailer::Base.deliveries).to be_empty, "another one was sent"
    end
  end

  describe "RESTRICT_NON_ADMIN_LOGINS" do
    render_views

    around do |example|
      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = "true"
      example.run
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end

    let(:closed_flash) { I18n.t("controllers.signins.create.closed") }

    describe "POST #create" do
      it "rejects a student with a correct password" do
        student = without_non_admin_login_restriction { FactoryBot.create(:student) }
        student.account.update_column(:failed_attempts, 1)

        expect {
          post :create, params: {
            account: {
              email: student.email,
              password: PasswordHelpers::VALID_PASSWORD
            }
          }
        }.to change { SecurityEvent.where(event_type: "login.closed").count }.by(1)
          .and not_change { SecurityEvent.where(event_type: "login.success").count }
          .and not_change { student.account.reload.last_logged_in_at }

        expect(response).to redirect_to(login_path)
        expect(flash[:error]).to eq(closed_flash)
        expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
        expect(student.account.reload.failed_attempts).to eq(1)
      end

      it "uses the existing failure copy for a wrong password" do
        student = without_non_admin_login_restriction { FactoryBot.create(:student) }

        expect {
          post :create, params: {
            account: {
              email: student.email,
              password: "wrong-password"
            }
          }
        }.to change { student.account.reload.failed_attempts }.by(1)
          .and not_change { SecurityEvent.where(event_type: "login.closed").count }

        remaining = Account::MAX_FAILED_ATTEMPTS - student.account.failed_attempts
        expect(response).to render_template(:new)
        expect(flash.now[:error]).to eq(
          I18n.t("controllers.signins.create.error_with_attempts", count: remaining)
        )
      end

      it "allows an admin with a correct password" do
        admin = FactoryBot.create(:admin)

        expect {
          post :create, params: {
            account: {
              email: admin.email,
              password: PasswordHelpers::VALID_PASSWORD
            }
          }
        }.to change { SecurityEvent.where(event_type: "login.success").count }.by(1)

        expect(response).to redirect_to(admin_dashboard_path)
      end
    end

    describe "GET #new" do
      it "clears a non-admin auth cookie and renders the login page" do
        student = without_non_admin_login_restriction { FactoryBot.create(:student) }
        sign_in(student)

        get :new

        expect(response).to be_successful
        expect(controller.get_cookie(CookieNames::AUTH_TOKEN)).to be_blank
        expect(response.body).not_to include("have an account yet?")
        expect(response.body).not_to include("Sign up")
      end

      it "shows the closed notice and hides signup without a cookie" do
        get :new

        expect(response).to be_successful
        expect(response.body).to include(I18n.t("views.signins.new.closed"))
        expect(response.body).not_to include("have an account yet?")
        expect(response.body).not_to include("Sign up")
      end
    end

    describe "DELETE #destroy" do
      it "records logout for a signed-in student" do
        student = without_non_admin_login_restriction { FactoryBot.create(:student) }
        sign_in(student)

        expect {
          delete :destroy
        }.to change {
          SecurityEvent.where(event_type: "logout", account_id: student.account_id).count
        }.by(1)

        expect(response).to redirect_to(login_path)
      end
    end
  end

  describe "when RESTRICT_NON_ADMIN_LOGINS is off" do
    render_views

    around do |example|
      original = ENV["RESTRICT_NON_ADMIN_LOGINS"]
      ENV.delete("RESTRICT_NON_ADMIN_LOGINS")
      example.run
    ensure
      ENV["RESTRICT_NON_ADMIN_LOGINS"] = original
    end

    describe "POST #create" do
      it "redirects a student to the student dashboard" do
        student = FactoryBot.create(:student)

        post :create, params: {
          account: {
            email: student.email,
            password: PasswordHelpers::VALID_PASSWORD
          }
        }

        expect(response).to redirect_to(student_dashboard_path)
      end
    end

    describe "GET #new" do
      it "shows the signup link" do
        get :new

        expect(response.body).to include("have an account yet?")
        expect(response.body).to include("Sign up")
      end
    end
  end
end
