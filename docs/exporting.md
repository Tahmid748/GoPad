# Export a game

Open the drop-down at the top, tap **Export** and choose what to make. Android, iPhone and iPad can all make every kind.

| | You get | Download, once |
|---|---|---|
| [iPhone and iPad](#iphone-and-ipad) | An `.ipa` to sideload | 24 MB |
| [Android](#android) | An `.apk` to install or share | 102 MB |
| [Xcode project](#xcode-project) | A ZIP to open on a Mac, for the App Store | 193 MB |
| [Web](#web) | A ZIP to upload to a site such as itch.io | 10 MB |
| [Windows, Linux and Mac](#windows-linux-and-mac) | A ZIP with the game | 37, 30 and 118 MB |
| Project ZIP | The project itself, for GoPad Engine or Godot | None |

The downloads are Godot's own export templates, from its official release. A stopped download goes on where it was. **Export > Downloads** shows them and deletes them.

## Settings

Each page has the icon, the version and files to add: Godot leaves out files it doesn't know, such as `.txt`, unless you name them. The game's name and which way it is held are in the drop-down's **Project settings**.

**All settings** has the rest of Godot's options, and says which ones need a computer. They are kept in `export_presets.cfg`, so Godot on a computer uses the same ones.

GoPad Engine leaves itself out of the game. It adds `LICENSES.txt`, with the notices that Godot and the software in it ask for. Keep that file with the game.

## Android

**Install** opens Android's installer. The first time, Android asks whether GoPad Engine may install apps. **Share** sends the APK to someone else, who gets the same question.

Android only updates a game with one that is signed by the same key. GoPad Engine makes a key with your first export and uses it for all your games. Removing GoPad Engine removes the key, so tap **Signing key > Save a copy** and keep it private. **Use a key I saved** brings it back, also on another device.

To publish an update, use the same app ID and raise `version/code`, both in **All settings**. Google Play asks for an AAB file, which GoPad Engine can't make.

## iPhone and iPad

The IPA isn't signed, because that takes an Apple ID. [Sideloading](sideloading.md) explains how to install it, and Apple's limits.

## Xcode project

Unpack the ZIP on a Mac, open the `.xcodeproj` with Xcode, and choose your team under **Signing & Capabilities**. From there it is a normal Xcode app: run it on a device, or use **Product > Archive** for the App Store. That needs a paid Apple Developer account.

## Web

On [itch.io](https://itch.io), create a project, choose **HTML** as its kind, upload the ZIP and tick **This file will be played in the browser**. Any other web host works too: put the unpacked files there. Opening `index.html` from a folder doesn't work, because browsers don't let a page load files that way.

## Windows, Linux and Mac

Computers warn about games from people they don't know. Getting rid of the warning costs money, so tell your players what to do:

| | What they see | What they do |
|---|---|---|
| Windows | "Windows protected your PC" | **More info**, then **Run anyway** |
| Mac | "Apple could not verify" | Open it once, then **System Settings > Privacy & Security > Open Anyway** |
| Linux | Nothing opens | Unpack the ZIP first. If needed, allow the file to run in its properties |

The Windows and Linux games are for 64-bit Intel and AMD computers. The Mac one runs on Intel and Apple chips.

## Not possible

AAB files for Google Play, Gradle builds and Android plugins, certificates for Windows and Mac, encrypted games, and C#.
