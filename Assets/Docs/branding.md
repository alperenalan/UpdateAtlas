# Branding

## Application icon

Update Atlas uses a single dark navy icon with a blue segmented package mark. The package represents the complete software inventory; separated top panels suggest multiple update sources being resolved into one coherent view.

The high-resolution transparent source is `Apple/UpdateAtlas/Assets.xcassets/AppIcon.appiconset/icon_1024x1024.png`; Xcode consumes the generated 16–1024 px representations in that asset catalog for Finder, Dock, and application metadata.

## Optional support link

The sidebar uses a compact native support link, and the one-time reminder uses an SF Symbol. Both open Alperen's supplied Buy Me a Coffee page. The third-party Buy Me a Coffee button graphic was removed from the repository before relicensing.

## Company names and logos

The Company menu is in the Library’s More Filters menu. It contains only companies found in the current installed inventory. The Company column and menu show the name and a 16 pt symbol. Search matches software names and company names. A selected company narrows the table while retaining ancestor rows needed for the ownership tree.

Company is presentation metadata. It never participates in catalog matching, update checks, package ownership, or update actions. Exact known bundle and package identities take precedence; otherwise matched catalog publishers supply the company. Unknown publishers remain unassigned. Minecraft Launcher (`com.mojang.*`) and Prism Minecraft instances (`prism-instance:*`) belong to Microsoft. Prism components and Java runtimes do not inherit Microsoft merely because they sit beneath a Minecraft instance.

Apple uses the macOS `apple.logo` SF Symbol. Every other company uses a text initial. Bundled
third-party marks were tried on a local development branch and left out of the public
repository: [Dell](https://www.dell.com/en-sg/lp/legal/trademarks),
[Cloudflare](https://www.cloudflare.com/trademark/) and
[NVIDIA](https://www.nvidia.com/en-gb/about-nvidia/legal-info/logo-brand-usage/) require written
permission, and [Raspberry Pi](https://www.raspberrypi.com/trademark-rules/) limits its logo to
genuine product listings. Add a mark only with its owner's permission on record.
