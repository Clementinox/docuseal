# Changes in this fork

This is a modified version of [DocuSeal](https://github.com/docusealco/docuseal), distributed under the
same AGPLv3 license with the Section 7(b) Additional Terms (the original DocuSeal attribution is kept in
all interactive user interfaces).

Modifications made in November 2026 for self-hosted use:

- **User roles**: Editor and Viewer roles in addition to Admin (`lib/ability.rb`, `app/models/user.rb`).
  - Admin: full access.
  - Editor: create, edit and send templates, manage submissions; can delete only own templates;
    no access to users, account settings, storage, e-signature, webhooks.
  - Viewer: read-only access to templates and submissions shared with them.
- **Private templates and sharing** (`lib/abilities/private_templates.rb`, `TemplateUserShare`,
  `template_user_shares` table):
  - Admins see everything. A "Everyone / Mine" switch on the templates dashboard and folder pages
    shows only templates they created. Submissions already have an Author filter.
  - Editors see templates they created and templates shared with them, the submissions of those
    templates, and submissions they sent themselves. They can send shared templates.
  - Viewers see only templates shared with them and their submissions.
  - The owner or an admin shares a template from its page ("Share with staff" button) with editors
    and viewers, as "Can view" (see it and its submissions; editors can also send it) or "Can edit"
    (also change it). Viewers never edit, so an edit share for a viewer is saved as view. Only the
    owner or an admin can share, archive or delete a template.
  - The rules also apply to search, the dashboard, folders, the API and MCP. Editors and viewers
    can't open a folder unless it holds a template they can see (or they created it), and editors
    rename or delete only folders they created.
  - The migration's timestamp is older than upstream's latest on purpose, so `db/schema.rb` keeps
    upstream's version line and the upstream merge doesn't conflict. Rails still runs it on startup.
    Going back to official DocuSeal leaves the table unused, and everyone sees everything again.
- **Template transfer**: Settings → Users → "Transfer templates" (admins only) moves all of a user's
  templates, including archived ones, to an active admin or editor, for example before archiving
  someone who leaves. Their submissions follow the templates.
- **Company logo**: upload a logo in Settings → Personalization; it replaces the header logo on
  signing pages. The "Powered by DocuSeal" attribution is kept.
- **Automated email reminders**: schedule up to three reminders in Settings → Notifications, with
  a customizable reminder email (Settings → Personalization, and per template).
- **Reply-To** in email templates and **unique recipients** enforcement are enabled.
- **Bulk send** from CSV or XLSX files in the "Upload List" tab when adding recipients.

Role permissions: admins can do everything; editors create and send templates and manage submissions,
but only delete their own templates and submissions and can't change users or settings; viewers can only
browse templates and submissions and download documents. Unknown roles get no permissions.

Features that were already available in the open-source edition and only need to be switched on in
Settings → Account: decline button, form delegation, expirable download links, enforced signing order.

## Automatic updates (GitHub Actions)

- `sync-upstream.yml` merges DocuSeal's `master` into `self-hosted-features` on the 1st and 15th of each month (or when run
  manually), runs CI on the result and waits for it, then starts `build-image.yml` only if CI passed
  (GitHub doesn't fire `workflow_run` for runs started by the built-in token, so the build has to be
  started directly). Running it by hand with "force" tests and builds even without new DocuSeal code.
  If DocuSeal changed the same lines as this fork, the run fails and GitHub
  emails the repository owner; the merge then has to be done by hand. It also fails if DocuSeal changed
  files under `.github/workflows`, because the built-in token can't push workflow changes.
- `ci.yml` can also be started manually (`workflow_dispatch` was added).
- `build-image.yml` builds `ghcr.io/clementinox/docuseal:latest` (plus a `DATE-SHA` tag) after CI passes
  on `self-hosted-features` (from a push), when started by `sync-upstream.yml`, or when run manually
  (optionally with a commit in `ref`).

## Emails

- The "Sent using DocuSeal open-source software" line is removed from emails
  (`app/views/shared/_email_attribution.html.erb`). The Section 7(b) additional terms only cover
  interactive user interfaces, so the "Powered by DocuSeal" attribution on web pages is kept.

## Conditional fields

- The template builder's conditional fields ("show this field only if…") are enabled
  (`data-with-conditions="true"` in `app/views/templates/edit.html.erb`). The signing form and server-side
  condition checks were already part of the open-source code.

## Single sign-on (OpenID Connect)

- A "Sign in with SSO" button on the sign-in page, for any OpenID Connect provider (Google Workspace,
  Microsoft Entra, Authentik, Keycloak, ...). No new gems: it uses the `jwt` and `faraday` gems DocuSeal
  already ships (`lib/oidc_sso.rb`, `app/controllers/oidc_sessions_controller.rb`).
- Only existing, active users can sign in this way; accounts are never created automatically.
  Password sign-in keeps working as a fallback.
- Settings → SSO shows whether it's configured and the redirect URI to register with the provider.
- Configured with environment variables on the DocuSeal container:

  | Variable | Example | Required |
  |---|---|---|
  | `OIDC_ISSUER` | `https://accounts.google.com` | yes |
  | `OIDC_CLIENT_ID` | from the provider | yes |
  | `OIDC_CLIENT_SECRET` | from the provider | yes |
  | `OIDC_ALLOWED_DOMAINS` | `example.org` (comma separated) | yes with Google, recommended otherwise |
  | `OIDC_BUTTON_LABEL` | `Sign in with Google` | no |

- Redirect URI to register with the provider: `https://<your DocuSeal URL>/auth/oidc/callback`.
- With Google as the issuer and `OIDC_ALLOWED_DOMAINS` set, only Google Workspace accounts of that
  domain are accepted (the `hd` claim is checked), not personal Gmail accounts.
- Signing in through the provider skips DocuSeal's own two-factor prompt; enforce 2-step verification
  at the provider. Suspending someone at the provider doesn't end DocuSeal access: also archive the
  user in DocuSeal when someone leaves.
