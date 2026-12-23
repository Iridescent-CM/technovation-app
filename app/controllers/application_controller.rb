class ApplicationController < ActionController::Base
  before_action :set_locale_from_url_parameter
  before_action :reject_restricted_non_admin_session

  include Pundit::Authorization

  include CookiesHelper
  include ForceTermsAgreement
  include ForceLocation
  include ForceChapterableSelection

  protect_from_forgery with: :exception

  add_flash_types :success
  add_flash_types :error

  helper_method :current_account,
    :current_scope,
    :current_profile,
    :current_profile_type,
    :current_session,
    :get_cookie,
    :chapter_ambassador,
    :impersonating?,
    :needs_filestack?

  def needs_filestack!
    @needs_filestack = true
  end

  def needs_filestack?
    @needs_filestack == true
  end

  rescue_from "ActionController::ParameterMissing" do |e|
    if e.message.include?("token")
      redirect_to token_error_path
    else
      raise e
    end
  end

  rescue_from "Rack::Timeout::RequestTimeoutException" do |e|
    redirect_to timeout_error_path(back: request.fullpath)
  end

  def current_account
    auth_token = get_cookie(CookieNames::AUTH_TOKEN)

    return current_session if current_session.authenticated?

    if !!auth_token
      @current_account ||= Account.find_by(auth_token: auth_token) || ::NullAuth.new
    else
      ::NullAuth.new
    end
  end

  def pundit_user
    current_account
  end

  def current_session
    return @current_session if defined?(@current_session)

    session_token = get_cookie(CookieNames::SESSION_TOKEN)

    @current_session = if !!session_token
      Account.find_by(
        session_token: get_cookie(CookieNames::SESSION_TOKEN)
      ) || ::NullAuth.new
    else
      ::NullAuth.new
    end
  end

  def impersonating?
    session[:admin_account_id_performing_impersonation].present? &&
      current_session.authenticated?
  end

  private

  def region_account
    if current_session.authenticated?
      current_session
    else
      current_account
    end
  end

  def save_redirected_path
    return if request.format.json?

    set_cookie(CookieNames::REDIRECTED_FROM, request.fullpath)
  end

  def require_unauthenticated
    if current_account.authenticated?
      redirect_to send(:"#{current_account.scope_name}_dashboard_path"),
        notice: t("controllers.application.already_authenticated")
    else
      true
    end
  end

  def require_signup_enabled
    SeasonToggles.registration_open? ||
      redirect_to(root_path, alert: "Signup is not open right now")
  end

  def force_logout
    remove_cookie(CookieNames::AUTH_TOKEN)
    remove_cookie(CookieNames::SESSION_TOKEN)
  end

  def setup_valid_profile_from_invitation(scope, *args)
    if args.length > 1
      invite = args[0]
      token = args[1]
    else
      token = args[0]
    end

    invite ||= UserInvitation.find_by(admin_permission_token: token)

    invite.opened!

    @profile = instance_variable_set(
      :"@#{scope}_profile",
      "#{scope}_profile".camelize.constantize.new(
        account_attributes: {email: invite.email}
      )
    )

    remove_cookie(CookieNames::AUTH_TOKEN)
    set_cookie(*invite.to_cookie_params)
  end

  def set_last_profile_used(scope)
    return if current_session.authenticated?

    if scope != get_cookie(CookieNames::LAST_PROFILE_USED)
      set_cookie(CookieNames::LAST_PROFILE_USED, scope)
    end
  end

  def current_profile
    ::NullProfile.new
  end

  def current_scope
    "NO_SCOPE_DEFINED_HERE"
  end

  def current_profile_type
    "NO_PROFILE_TYPE_DEFINED_HERE"
  end

  def reject_restricted_non_admin_session
    return if controller_path == "signins" && action_name == "destroy"
    return unless restricted_non_admin_session?

    account = current_account
    SecurityEventLogger.log(
      event_type: "login.closed",
      account: account,
      actor: account,
      request: request
    )

    remove_cookie(CookieNames::AUTH_TOKEN)
    remove_cookie(CookieNames::SESSION_TOKEN)
    session.delete(:admin_account_id_performing_impersonation)
    @current_account = ::NullAuth.new
    @current_session = ::NullAuth.new

    return if controller_path == "signins" && action_name == "new"

    redirect_to login_path, error: t("controllers.signins.create.closed")
  end

  def restricted_non_admin_session?
    return false unless NonAdminLoginRestriction.enabled?
    return false unless current_account.authenticated?
    return false if current_account.admin? && !current_account.deactivated?
    return false if current_session.authenticated? && active_admin_auth_cookie?

    true
  end

  def active_admin_auth_cookie?
    token = get_cookie(CookieNames::AUTH_TOKEN)
    return false if token.blank?

    Account.joins(:admin_profile)
      .where(deactivated_at: nil)
      .exists?(auth_token: token)
  end

  def set_locale_from_url_parameter
    I18n.locale = params[:lang].presence_in(I18n.available_locales.map(&:to_s)) || :en
  end

  def default_url_options
    if [
      "media_consents",
      "parental_consents"
    ].include?(controller_name)
      {lang: I18n.locale}
    else
      {}
    end
  end
end
