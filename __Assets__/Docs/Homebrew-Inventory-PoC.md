# Homebrew inventory behavior

The Homebrew PoC lives in `Apple/Proofs/Homebrew/`. Homebrew's installed JSON distinguishes explicitly requested formulae from dependency formulae through `installed_on_request`. Homebrew's own [inventory guide](https://docs.brew.sh/Homebrew-Inventory-and-SBOM) describes that field; the [manpage](https://docs.brew.sh/Manpage) exposes the corresponding `brew list` filters.

Update Atlas shows a verified Homebrew installation as its own command-line tool and package-manager row. A live scan reads its version from `brew --version`; an offline scan shows `Unknown` because the local formula receipts do not establish Homebrew's current version. No Homebrew self-update source is claimed.

The Software sidebar has **Homebrew Installations** for requested formulae and casks, and **Homebrew Dependencies** for dependency formulae. Both retain Homebrew as their update mechanism, with the mug symbol and “Managed by Homebrew” label. The Package Managers view also contains the Homebrew manager row. CLI JSON adds `packageManager` and `homebrewRole` (`manager`, `direct`, or `dependency`) for the same distinction.

Dependency formulae can report a newer Homebrew version, but Update Atlas does not offer a one-item upgrade action for them. A requested package's Homebrew upgrade may still update its required dependencies. Cask ownership is asserted only when Homebrew's cask metadata names the exact `.app` target. The dependency role describes installation intent; it does not claim which particular app currently requires the package.

An offline scan reads `INSTALL_RECEIPT.json`, uses the `opt` link to select the active keg when multiple versions are retained, preserves the requested/dependency flag, and never runs `brew`. It does not claim current availability from stored receipts. The GUI and CLI both use the same discovery and classification path.
