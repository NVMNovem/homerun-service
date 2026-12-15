# Privacy

<!-- The service shows this at /privacy (Frontend/Views/PrivacyPage.swift); change both together. -->

What a Homerun service learns about the people and Macs that use it. This applies to Novem's shared
instance and to every self-hosted one.

| What | Why | Kept |
|---|---|---|
| Your GitHub login | To check that you administer the organisation or repository you serve | With your session, until it is unused for 30 days or you sign out; and in the audit log |
| The name your Mac gives itself | So the audit log says which Mac minted a runner | As above |
| Which runners were minted or removed, and which `HOMERUN_` variables were set, for which target and when | The audit log, for security | Until the operator removes it |
| Queued jobs of repositories the App is installed on (id, run id, labels) | To tell Macs about work | In memory only |

The service does not store GitHub tokens, does not read your code, sends no telemetry, and shares
nothing with third parties. The GitHub App can only do what its permissions allow, and only on the
repositories you install it on. To remove everything, uninstall the App and sign your Macs out.

Questions or a deletion request for Novem's instance: open an issue on this repository, or contact
Novem directly.
