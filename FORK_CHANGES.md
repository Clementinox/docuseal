# Changes in this fork

This is a modified version of [DocuSeal](https://github.com/docusealco/docuseal), distributed under the
same AGPLv3 license with the Section 7(b) Additional Terms (the original DocuSeal attribution is kept in
all interactive user interfaces).

Modifications made in November 2026 for self-hosted use:

- **User roles**: Editor and Viewer roles in addition to Admin (`lib/ability.rb`, `app/models/user.rb`).
  - Admin: full access.
  - Editor: create, edit and send templates, manage submissions; can delete only own templates;
    no access to users, account settings, storage, e-signature, webhooks.
  - Viewer: read-only access to templates and submissions.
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
