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

Features that were already available in the open-source edition and only need to be switched on in
Settings → Account: decline button, form delegation, expirable download links, enforced signing order.

## Automatic updates (GitHub Actions)

- `sync-upstream.yml` merges DocuSeal's `master` into `self-hosted-features` every Monday (or when run
  manually) and starts CI. If DocuSeal changed the same lines as this fork, the run fails and GitHub
  emails the repository owner; the merge then has to be done by hand. It also fails if DocuSeal changed
  files under `.github/workflows`, because the built-in token can't push workflow changes.
- `ci.yml` can also be started manually (`workflow_dispatch` was added).
- `build-image.yml` builds `ghcr.io/clementinox/docuseal:latest` (plus a `DATE-SHA` tag) after CI passes
  on `self-hosted-features`, or when run manually.

## Emails

- The "Sent using DocuSeal open-source software" line is removed from emails
  (`app/views/shared/_email_attribution.html.erb`). The Section 7(b) additional terms only cover
  interactive user interfaces, so the "Powered by DocuSeal" attribution on web pages is kept.

## Conditional fields

- The template builder's conditional fields ("show this field only if…") are enabled
  (`data-with-conditions="true"` in `app/views/templates/edit.html.erb`). The signing form and server-side
  condition checks were already part of the open-source code.
