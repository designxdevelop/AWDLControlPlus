# AWDL Control Plus

Turns off AWDL while you play or stream games over Wi-Fi, so it can't cause network lag spikes. It comes back on when you switch away.

AWDL (Apple Wireless Direct Link) is the part of macOS behind AirDrop and Continuity. It makes your Wi-Fi hop between channels, which can show up as lag in online games and game streaming.

This is a fork of [AWDL Control](https://github.com/james-howard/AWDLControl) by James Howard. It adds a **Game Apps** menu, so apps that macOS doesn't treat as games can turn AWDL off too. Parsec and Moonlight are on the list from the start.

## Install

1. [Download the latest release](https://github.com/designxdevelop/AWDLControlPlus/releases/latest/download/AWDLControlPlus.zip) and unzip it. You need macOS 13 or later.
2. Drag AWDLControlPlus.app to your Applications folder.
3. If you use the original AWDL Control, quit it and move it to the Trash. If both are running, they fight over AWDL.
4. Open AWDLControlPlus.app and click **Register Helper**. macOS asks for your approval.

The app is signed and notarized, and it updates itself from this repo's releases.

## Use

Click the gear icon in the menu bar to pick a mode:

* **Game Mode**: AWDL is off while a game, or an app on your Game Apps list, is in front and you're on Wi-Fi.
* **AWDL On**: AWDL stays on, as on any Mac.
* **AWDL Off**: AWDL stays off until you change it.

To add an app, choose **Game Apps > Add App…**. To remove one, click it in the same menu.

Removing the menu bar icon quits the app, so AWDL can't stay off without you noticing. To hide the icon and keep the app running, hold Option while you click it and choose **Hide AWDL Control Plus**. Open the app from the Finder to bring the icon back.

## Uninstall

Quit the app from its menu, move AWDLControlPlus.app to the Trash and empty it. The helper lives inside the app, so it goes too.

## Build from source

You need Xcode and an Apple developer team. Pass your team ID; there's nothing to edit:

```
xcodebuild -project AWDLControl.xcodeproj -scheme AWDLControl -configuration Release -derivedDataPath build DEVELOPMENT_TEAM=YOURTEAMID build
```

The helper runs as root, so it only accepts commands from an app signed by the team that built it.

## Release

```
./release.sh 1.2.0 "What changed"
```

This builds, signs and notarizes the app, then uploads a draft release. Publishing the draft sends the update to everyone.

## How it works

In older versions of macOS, running the following command in the Terminal could reliably disable AWDL:

```
sudo ifconfig awdl0 down
```

In recent macOS, the system will automatically bring the `awdl0` interface back up, which limits the effectiveness of that command.

AWDL Control Plus efficiently automates keeping the `awdl0` interface down by monitoring network route changes and immediately bringing the interface back down if some other system component tries to bring it back up. Hat tip to [awdlkiller](https://github.com/jamestut/awdlkiller) by James Nugraha, which is a command line tool that originally implemented this idea!

### Helper Service

The AWDL Control Plus Helper is a new style bundled LaunchDaemon, registered with [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice/daemon(plistname:)?language=objc). The big advantage of this compared to old style LaunchDaemons is the daemon and its launchd plist are part of the app bundle. This means the app can be relocated without issue, and uninstallation is as simple as dragging the app to the Trash without worrying about any orphaned plists or programs cluttering up the filesystem or, worse, still running in the background.

The helper daemon is necessary because elevated privileges are required to bring network interfaces up or down.

The helper only runs when the main AWDL Control Plus application with the user interface is also running. When you quit AWDL Control Plus, the daemon brings `awdl0` back up, and exits itself. This means there is never any hidden background software running on your computer that you can't see. We just need the daemon for the elevated privileges.

The helper is intentionally as simple as possible to limit the risk of running code with elevated privileges. All it can do is bring `awdl0` up or hold it down. The rest of the app logic runs in the UI process.

### Game Mode

AWDL Control Plus uses approximately the same mechanism as macOS does to determine when to activate Game Mode. An app counts as a game when it is on your Game Apps list, or when its Info.plist contains either:

* `LSApplicationCategoryType = "public.app-category.games"`
* `LSSupportsGameMode = true`

## License

[MIT](LICENSE.txt). Original app © James Howard.
