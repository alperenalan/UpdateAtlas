# Hermes Agent and CLI source resolution

Observed on 2026-10-30: `~/.local/bin/hermes` is an executable shell launcher for `~/.hermes/hermes-agent/.hermes/bin/hermes`; the latter runs the managed Python runtime against the same source checkout. The checkout's `HEAD` is detached at commit `297552a9d646119871391d202509822cd86330df`, tagged `v0.22.1`, with the official `NousResearch/hermes-agent` origin. No per-install `update` channel is configured, so the official checkout follows the stable release channel. The GitHub latest release endpoint reported `v0.22.5` on this date. These are observations from this Mac, not defaults inferred for every installation.

Update Atlas shows the checkout as **Hermes Agent** and the verified launcher beneath it as **Hermes CLI**. The CLI shares the Agent version and update owner; it is not a separate package. A detached `HEAD` at a published stable tag is expected and does not invalidate source discovery. For an official source checkout with a verified stable tag, Update Atlas compares the installed semantic version with the latest published stable GitHub release. An explicit per-install `main` channel compares the installed revision against official `main`. Unknown origins, channels and untagged stable checkouts remain pending. Scans do not run `hermes update --check` because Hermes documents that it can fetch and write Git metadata. Update Atlas never runs `hermes update` during a scan; Hermes owns application of the update.

Sources: [Hermes updating documentation](https://github.com/NousResearch/hermes-agent/blob/main/website/docs/getting-started/updating.md), [official latest release API](https://api.github.com/repos/NousResearch/hermes-agent/releases/latest), and the installed checkout's `hermes_cli/update_channel.py` and `hermes_cli/source_releases.py`.

Channel configuration fails closed: a missing config uses the official stable default, but an
existing config needs a recognized installation record with the matching canonical path and
an explicit supported channel. The reader supports the existing two-space block format;
other YAML layouts, unresolved/partial records and unknown channels remain source-pending
rather than silently selecting stable. It does not rewrite the user's settings.
