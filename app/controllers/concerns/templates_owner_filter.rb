# frozen_string_literal: true

# Fork-only: lets admins switch the templates dashboard between everyone's templates and their own
# (see FORK_CHANGES.md). Editors and viewers already see only their own and shared templates.
module TemplatesOwnerFilter
  extend ActiveSupport::Concern

  OWNER_FILTERS = %w[all me].freeze
  OWNER_FILTER_COOKIE = :dashboard_templates_owner

  included do
    helper_method :templates_owner_filter
  end

  def templates_owner_filter
    return 'all' unless can?(:manage, :templates_owner_filter)

    @templates_owner_filter ||= begin
      cookies.permanent[OWNER_FILTER_COOKIE] = params[:owner] if params[:owner].in?(OWNER_FILTERS)

      cookies.permanent[OWNER_FILTER_COOKIE].presence_in(OWNER_FILTERS) || 'all'
    end
  end

  def apply_templates_owner_filter(templates)
    templates_owner_filter == 'me' ? templates.where(author_id: current_user.id) : templates
  end
end
