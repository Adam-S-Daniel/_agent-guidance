# Health audit escalation email

`.github/workflows/health-escalation.yml` runs daily. It finds every health-audit tracking issue ("Workflow runs are failing (automated health audit)", label `ci`) open more than 7 days in any repo of either owner. It emails each one once ([#757](https://github.com/Adam-S-Daniel/_agent-guidance/issues/757), owner decision 5).

The ledger is an issue in this repo labeled `health-escalation`. It lists those issues and marks each `emailed` or `email pending`. An issue that closes drops off. `scripts/health-escalation.js` has the rules.

## What Adam provides for the email

Until these exist, each run posts a notice that email is off and keeps the ledger. Every pending issue is emailed by the first run after they are in place.

1. **A GitHub App for the email, separate from `agents-md-sync`.** Create it under Adam-S-Daniel (Settings → Developer settings → GitHub Apps → New):
   - turn the webhook off;
   - give it the repository permission **Actions: Read and write**, and nothing else;
   - make it installable "Only on this account".

   This is the same App cms-platform's stuck-publish email uses; one App serves both. See cms-platform's `docs/CONSUMER-PROVISIONING.md`, "Stuck-publish email".
2. **Install it on `Adam-S-Daniel/fastmail-actions` only.** Its `send-self-alert.yml` takes `subject` and `body` inputs and mails Adam.
3. **On this repo:**
   - the variable `SELF_ALERT_APP_ID`, set to the App's Client ID: `gh variable set SELF_ALERT_APP_ID --body <Client ID> -R Adam-S-Daniel/_agent-guidance`;
   - the secret `SELF_ALERT_APP_PRIVATE_KEY`, set to its private key: `gh secret set SELF_ALERT_APP_PRIVATE_KEY -R Adam-S-Daniel/_agent-guidance < <key.pem>`.

The fleet reads use the existing `agents-md-sync` App (`APP_CLIENT_ID`, `APP_PRIVATE_KEY`), down-scoped to issue reads.

## What is public

fastmail-actions is public, so the email's subject and body show in its run metadata. This repo's logs and the ledger are public too.

- A public repo's issue is linked.
- A private repo's issue appears only as a count, in the email and in the ledger. The ledger keeps only its issue's node id.
- The log prints counts, never a title, a body or a repository name.
