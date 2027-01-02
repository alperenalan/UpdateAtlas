import Foundation

/// What a known app is for, in a few words, for the moment when its name says nothing any more.
/// An app is matched by its bundle identifier only; one that is not listed here gets no invented text.
enum SoftwarePurpose {
    /// The English text is the catalog key, and the CLI prints it as it is.
    static let table: [(text: String, bundleIdentifiers: [String])] = [
        // Web, mail and messages
        ("Web browser", [
            "com.apple.Safari", "com.google.Chrome", "com.microsoft.edgemac", "org.mozilla.firefox", "company.thebrowser.Browser",
            "com.brave.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "com.operasoftware.OperaGX", "app.zen-browser.zen",
            "org.mozilla.com.zen.browser", "com.kagi.kagimacOS", "com.duckduckgo.macos.browser", "net.waterfox.waterfox",
            "org.mozilla.librewolf", "org.ablaze.floorp", "org.chromium.Chromium", "com.electron.min", "com.sigmaos.sigmaos.macos",
            "com.pushplaylabs.sidekick"]),
        ("Browser for the Tor network", ["org.torproject.torbrowser"]),
        ("Email", [
            "com.microsoft.Outlook", "org.mozilla.thunderbird", "com.mimestream.Mimestream", "com.readdle.SparkDesktop",
            "com.superhuman.electron", "com.mailspring.mailspring"]),
        ("Messaging and calls", [
            "com.tinyspeck.slackmacgap", "com.microsoft.teams2", "com.microsoft.teams", "com.hnc.Discord", "com.hnc.DiscordPTB",
            "dev.vencord.vesktop", "ru.keepcoder.Telegram", "org.telegram.desktop", "net.whatsapp.WhatsApp",
            "org.whispersystems.signal-desktop", "im.riot.app", "com.skype.skype", "im.beeper", "com.automattic.beeper.desktop"]),
        ("Video meetings", ["us.zoom.xos", "Cisco-Systems.Spark"]),
        ("News feed reader", ["com.ranchero.NetNewsWire-Evergreen"]),
        // Artificial intelligence
        ("AI assistant", [
            "com.openai.codex", "com.openai.chat", "com.anthropic.claudefordesktop", "com.google.GeminiMacOS", "com.quora.poe.electron",
            "ai.perplexity.mac"]),
        ("Shows how much of an AI plan is used", ["com.steipete.codexbar"]),
        ("AI agent", ["com.nousresearch.hermes", "com.nousresearch.hermes-bundled"]),
        ("Runs AI models on this Mac", [
            "com.electron.ollama", "ai.elementlabs.lmstudio", "jan.ai.app", "com.nomic.gpt4all", "com.AnythingLLM", "app.msty.Msty",
            "ai.unsloth.studio", "direct-cli:ollama-cli"]),
        ("Creates images with AI", [
            "com.liuliu.draw-things", "com.divamgupta.diffusionbee", "org.comfy.ComfyUI", "com.todesktop.241012ess7yxs0e"]),
        ("Turns speech into text", ["com.goodsnooze.MacWhisper", "com.superduper.superwhisper"]),
        // Development
        ("Develops apps for Apple devices", ["com.apple.dt.Xcode"]),
        ("Develops Android apps", ["com.google.android.studio"]),
        ("Code editor", [
            "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.vscodium", "dev.zed.Zed", "com.exafunction.windsurf",
            "com.todesktop.230313mzl4w4u92", "com.google.antigravity", "com.google.antigravity-ide", "com.sublimetext.4", "com.panic.Nova",
            "com.barebones.bbedit", "com.macromates.TextMate", "Fleet.app", "com.jetbrains.fleet"]),
        ("Text editor", ["com.coteditor.CotEditor"]),
        ("AI coding agent", [
            "ai.opencode.desktop", "direct-cli:claude-code", "direct-cli:codex-cli", "direct-cli:opencode", "direct-cli:muse-code",
            "direct-cli:antigravity-cli"]),
        ("Development environment", [
            "com.jetbrains.intellij", "com.jetbrains.intellij.ce", "com.jetbrains.pycharm", "com.jetbrains.pycharm.ce",
            "com.jetbrains.WebStorm", "com.jetbrains.goland", "com.jetbrains.CLion", "com.jetbrains.rustrover",
            "com.jetbrains.PhpStorm", "com.jetbrains.rider", "com.jetbrains.rubymine"]),
        ("Installs and updates JetBrains tools", ["com.jetbrains.toolbox"]),
        ("Terminal", [
            "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty",
            "com.github.wez.wezterm", "org.tabby", "co.zeit.hyper", "com.raphaelamorim.rio", "dev.commandline.waveterm"]),
        ("Runs containers", [
            "com.docker.docker", "dev.kdrag0n.OrbStack", "io.podmandesktop.PodmanDesktop", "io.rancherdesktop.app"]),
        ("Kubernetes management", ["com.electron.kontena-lens"]),
        ("Sends and tests API requests", [
            "com.postmanlabs.mac", "com.insomnia.app", "com.usebruno.app", "com.luckymarmot.Paw"]),
        ("Inspects network traffic", ["com.proxyman.NSProxy", "com.xk72.Charles", "org.wireshark.Wireshark"]),
        ("Database client", [
            "com.tinyapp.TablePlus", "org.jkiss.dbeaver.core.product", "com.sequelace.SequelAce", "at.eggerapps.Postico",
            "com.mongodb.compass", "org.redislabs.redisinsight-v2", "org.pgadmin.pgadmin4", "io.beekeeperstudio.desktop",
            "net.sourceforge.sqlitebrowser", "com.jetbrains.datagrip"]),
        ("Git client", [
            "com.github.GitHubClient", "com.DanPristupov.Fork", "com.torusknot.SourceTreeNotMAS", "com.axosoft.gitkraken",
            "com.fournova.Tower3", "com.gitbutler.app", "com.sublimemerge"]),
        ("Compares files and folders", [
            "app.kaleidoscope.v4", "com.blackpixel.kaleidoscope", "com.ScooterSoftware.BeyondCompare"]),
        ("Transfers files to and from servers", [
            "com.panic.Transmit", "ch.sudo.cyberduck", "org.filezilla-project.filezilla", "io.mountainduck"]),
        ("Connects to remote computers", [
            "com.termius-dmg.mac", "com.lemonmojo.RoyalTSX.App", "tv.parsec.www", "com.citrix.receiver.nomas"]),
        ("Game engine", ["org.godotengine.godot"]),
        ("Manages Unity versions and projects", ["com.unity3d.unityhub"]),
        ("Tries beta versions of apps", ["com.apple.TestFlight"]),
        ("Symbol library for app design", ["com.apple.SFSymbols"]),
        // Notes, documents and planning
        ("Note-taking", [
            "notion.id", "com.electron.logseq", "com.anytype.anytype", "io.capacities.app", "com.lukilabs.lukiapp", "pro.affine.app",
            "net.cozic.joplin-desktop", "org.standardnotes.standardnotes", "com.automattic.simplenote", "com.appflowy.appflowy",
            "com.microsoft.onenote.mac"]),
        ("Markdown notes", ["md.obsidian"]),
        ("Markdown editor", ["abnerworks.Typora", "com.github.marktext.marktext", "pro.writer.mac"]),
        ("Word processing", ["com.microsoft.Word", "com.apple.iWork.Pages"]),
        ("Spreadsheets", ["com.microsoft.Excel", "com.apple.iWork.Numbers"]),
        ("Presentations", ["com.microsoft.Powerpoint", "com.apple.iWork.Keynote"]),
        ("PDF reader", ["net.sourceforge.skim-app.skim", "com.readdle.PDFExpert-Mac"]),
        ("Calendar", [
            "com.cron.electron", "com.flexibits.fantastical2.mac", "com.busymac.busycal3", "so.amie.electron-app",
            "com.morgen.morgendesktop"]),
        ("To-do lists", [
            "com.todoist.mac.Todoist", "com.TickTick.task.mac", "com.omnigroup.OmniFocus4", "com.omnigroup.OmniFocus3"]),
        ("Project tracking", ["com.linear"]),
        ("Mind maps and whiteboards", ["net.xmind.vana.app", "com.electron.realtimeboard"]),
        ("Flashcards for learning", ["net.ichi2.anki"]),
        ("Collects research sources", ["org.zotero.zotero"]),
        ("E-book library", ["net.kovidgoyal.calibre"]),
        ("Scans documents", ["jp.co.canon.ij.scanutility2"]),
        // Design, photo, video and sound
        ("Graphic design", [
            "com.canva.affinity", "com.seriflabs.affinitydesigner2", "com.seriflabs.affinitypublisher2", "com.canva.CanvaDesktop",
            "org.inkscape.Inkscape"]),
        ("Interface design", ["com.figma.Desktop", "com.bohemiancoding.sketch3", "com.framer.electron"]),
        ("3D design and animation", ["org.blenderfoundation.blender", "com.spline.design"]),
        ("Photo editing", [
            "com.seriflabs.affinityphoto2", "org.gimp.gimp-2.10", "org.gimp.gimp", "org.darktable"]),
        ("Digital painting", ["org.krita"]),
        ("Pixel art", ["org.aseprite.Aseprite"]),
        ("Shrinks image files", ["net.pornel.ImageOptim"]),
        ("Video player", ["com.colliderli.iina", "org.videolan.vlc", "io.mpv", "com.firecore.infuse"]),
        ("Plays a media library", ["tv.plex.desktop"]),
        ("Media server", ["com.plexapp.plexmediaserver", "Jellyfin.Server"]),
        ("Video editing", ["com.lemon.lvoverseas", "com.apple.iMovieApp", "com.apple.FinalCut"]),
        ("Converts video files", ["fr.handbrake.HandBrake", "com.charliemonroe.Permute-3"]),
        ("Downloads videos", ["com.charliemonroe.Downie-4"]),
        ("Records the screen", [
            "com.loom.desktop", "com.timpler.screenstudio", "net.telestream.screenflow10", "com.techsmith.camtasia2024",
            "com.techsmith.camtasia2023", "com.obsproject.obs-studio"]),
        ("Takes screenshots", ["pl.maketheweb.cleanshotx", "cc.ffitch.shottr"]),
        ("Audio editing", ["org.audacityteam.audacity"]),
        ("Music production", [
            "com.cockos.reaper", "com.ableton.live", "com.image-line.flstudio", "com.apple.garageband10", "com.apple.logic10"]),
        ("Controls the Mac’s sound", [
            "com.rogueamoeba.soundsource", "com.bitgapp.eqmac", "com.rogueamoeba.audiohijack", "com.rogueamoeba.Loopback",
            "audio.existential.BlackHole2ch"]),
        ("Music streaming", ["com.spotify.client", "com.tidal.desktop"]),
        ("Recognizes songs", ["com.shazam.mac.Shazam"]),
        // The Mac itself
        ("Opens apps and files from the keyboard", [
            "com.raycast.macos", "com.runningwithcrayons.Alfred", "at.obdev.LaunchBar"]),
        ("Arranges windows", [
            "com.knollsoft.Rectangle", "com.knollsoft.Hookshot", "com.crowdcafe.windowmagnet", "com.hegenberg.BetterSnapTool",
            "bobko.aerospace", "com.amethyst.Amethyst", "com.MrKai77.Loop"]),
        ("Switches between windows", ["com.lwouis.alt-tab-macos"]),
        ("Tidies the menu bar", ["com.jordanbaird.Ice", "com.surteesstudios.Bartender", "com.dwarvesv.minimalbar"]),
        ("Shows system activity", ["eu.exelban.Stats", "com.bjango.istatmenus"]),
        ("Battery health", ["com.apphousekitchen.aldente-pro", "com.coconut-flavour.coconutBattery"]),
        ("Fan and temperature control", ["com.crystalidea.macsfancontrol", "com.tunabellysoftware.tgpro"]),
        ("Display settings", [
            "pro.betterdisplay.BetterDisplay", "me.guillaumeb.MonitorControl", "fyi.lunar.Lunar", "Qisda.DDPM"]),
        ("Keyboard and mouse settings", [
            "org.pqrs.Karabiner-Elements.Settings", "com.lujjjh.LinearMouse", "com.caldis.Mos", "com.noahnuebling.mac-mouse-fix",
            "jp.plentycom.app.SteerMouse", "com.pilotmoon.scroll-reverser", "com.logi.optionsplus", "com.logitech.Logi-Options",
            "com.hegenberg.BetterTouchTool"]),
        ("Automates tasks", [
            "org.hammerspoon.Hammerspoon", "com.stairways.keyboardmaestro.editor", "com.noodlesoft.Hazel"]),
        ("Clipboard history", ["org.p0deje.Maccy", "com.wiheads.paste"]),
        ("Holds files while you drag them", [
            "me.damirstuhec.dropover-mac", "at.EternalStorms.Yoink-setapp", "at.EternalStorms.Yoink"]),
        ("Keeps the Mac awake", ["info.marcel-dierkes.KeepingYouAwake"]),
        ("Removes apps with their leftover files", ["net.freemacsoft.AppCleaner", "com.alienator88.Pearcleaner"]),
        ("Mac maintenance", ["com.macpaw.CleanMyMac4", "com.macpaw.CleanMyMac5", "com.titanium.OnyX"]),
        ("Shows what uses disk space", [
            "com.daisydiskapp.DaisyDiskStandAlone", "net.sourceforge.grandperspectiv", "com.omnigroup.OmniDiskSweeper"]),
        ("Opens and creates archives", ["com.aone.keka", "com.macitbetter.betterzip"]),
        ("Writes system images to drives", ["io.balena.etcher", "com.raspberrypi.rpi-imager"]),
        ("Checks apps for updates", [
            "com.max-langer.Latest", "com.alperenalan.updateatlas", "com.alperenalan.updateatlas.dev"]),
        ("Manages Homebrew packages", ["com.davidbures.cork", "dev.aerolite.Applite"]),
        // Safety, storage and network
        ("Password manager", [
            "com.1password.1password", "com.bitwarden.desktop", "org.keepassxc.keepassxc", "in.sinew.Enpass-Desktop",
            "me.proton.pass.electron"]),
        ("VPN", [
            "ch.protonvpn.mac", "net.mullvad.vpn", "io.tailscale.ipn.macos", "com.cloudflare.1dot1dot1dot1.macos", "com.nordvpn.macos",
            "com.expressvpn.ExpressVPN", "com.wireguard.macos", "net.tunnelblick.tunnelblick", "com.viscosityvpn.Viscosity",
            "com.kaspersky.ksec"]),
        ("Firewall", ["at.obdev.littlesnitch", "com.objective-see.lulu.app"]),
        ("Watches for suspicious software", [
            "com.objective-see.KnockKnock", "com.objective-see.oversight.app", "com.objective-see.blockblock.helper"]),
        ("Blocks ads", ["com.adguard.mac.adguard"]),
        ("Encrypts files", ["org.cryptomator", "fr.idrix.VeraCrypt"]),
        ("Cloud storage", [
            "com.getdropbox.dropbox", "com.google.drivefs", "com.nextcloud.desktopclient", "ch.protonmail.drive", "mega.mac",
            "com.microsoft.OneDrive"]),
        ("Keeps files the same on several devices", ["com.github.xor-gate.syncthing-macosx"]),
        ("Sends files to nearby devices", ["org.localsend.localsendApp"]),
        ("Backups", [
            "com.haystacksoftware.Arq", "com.bombich.ccc", "com.blacey.SuperDuper", "com.backblaze.Backblaze"]),
        ("Torrent downloads", ["org.m0k.transmission", "org.qbittorrent.qBittorrent"]),
        // Other systems and games
        ("Runs Windows apps", [
            "com.codeweavers.CrossOver", "com.isaacmarovitz.Whisky", "com.paulthetall.portingkit", "io.github.kegworks-app.kegworks",
            "app.getmythic.Mythic", "org.winehq.wine-stable"]),
        ("Virtual machines", [
            "com.utmapp.UTM", "com.vmware.fusion", "com.parallels.desktop.console", "org.virtualbox.app.VirtualBox"]),
        ("Game store and library", [
            "com.valvesoftware.steam", "com.gog.galaxy", "com.epicgames.EpicGamesLauncher", "com.epicgames.eglv2",
            "com.heroicgameslauncher.hgl", "net.battle.app", "com.ea.mac.eaapp", "com.riotgames.RiotGames.RiotClient", "io.itch.mac"]),
        ("Starts and manages Minecraft", [
            "org.prismlauncher.PrismLauncher", "com.mojang.minecraftlauncher", "com.modrinth.theseus"]),
        ("Plays games from the cloud", ["com.nvidia.gfnpc.mall"]),
        ("Plays games from another computer", ["com.moonlight-stream.Moonlight"]),
        ("Game console emulator", [
            "org.openemu.OpenEmu", "org.dolphin-emu.dolphin", "net.pcsx2.PCSX2", "net.rpcs3.rpcs3", "org.ppsspp.ppsspp",
            "com.github.stenzek.duckstation", "com.libretro.RetroArch"])
    ]

    private static let textByIdentifier = Dictionary(
        table.flatMap { row in row.bundleIdentifiers.map { ($0.lowercased(), row.text) } }, uniquingKeysWith: { first, _ in first })

    private static let gameTexts: Set<String> = [
        "Game store and library", "Starts and manages Minecraft", "Plays games from the cloud",
        "Plays games from another computer", "Game console emulator"
    ]

    static func isAboutGames(_ bundleIdentifier: String) -> Bool {
        englishText(for: bundleIdentifier).map(gameTexts.contains) ?? false
    }

    static func englishText(for bundleIdentifier: String) -> String? { textByIdentifier[bundleIdentifier.lowercased()] }
}

extension InstalledApplication {
    /// What the item is for: our own words, then Homebrew's (English) description.
    var purposeText: String? {
        if let known = SoftwarePurpose.englishText(for: bundleIdentifier) {
            return AppL10n.bundle.localizedString(forKey: known, value: nil, table: nil)
        }
        if let package = packageProvenance, [.homebrewCask, .homebrewFormula].contains(package.manager),
           let summary = package.summary, !summary.isEmpty { return summary }
        return nil
    }

    /// Without Homebrew's English text when the interface has another language, for rows that mix it with other facts.
    var localizedPurposeText: String? {
        SoftwarePurpose.englishText(for: bundleIdentifier) != nil || AppL10n.locale.language.languageCode?.identifier == "en"
            ? purposeText : nil
    }
}
