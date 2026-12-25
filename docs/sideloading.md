# Put an app on an iPhone or iPad without the App Store

This works for GoPad Engine itself and for the games you export with it. Both are `.ipa` files that aren't signed. Apple's devices only open signed apps, so a tool signs the file with your own Apple ID while it installs it.

## With a computer: Sideloadly

1. Install [Sideloadly](https://sideloadly.io) on Windows or a Mac. On Windows it also needs iTunes and iCloud from Apple's website, not from the Microsoft Store.
2. Connect the iPhone or iPad with a cable and tap **Trust** on it.
3. Drag the `.ipa` into Sideloadly, enter your Apple ID and press **Start**.
4. On the device, open **Settings > General > VPN & Device Management**, tap your Apple ID and trust it.
5. On iOS 16 or later, turn on **Settings > Privacy & Security > Developer Mode**. The device restarts. The switch only shows up once an app has been sideloaded.

## Without a computer after the first time: SideStore

[SideStore](https://sidestore.io) is an app that signs and renews other apps on the device itself. Setting it up needs a computer once; its website has the steps. After that, open an exported game with **Share** and SideStore.

## Limits of a free Apple ID

| | Free | Apple Developer Program, paid yearly |
|---|---|---|
| An app keeps opening for | 7 days, then install it again. Your files stay if you don't delete the app | 1 year |
| Sideloaded apps at a time | 3 | No such limit |
| App Store and TestFlight | No | Yes, with the [Xcode project](exporting.md#xcode-project) |

These tools aren't made by GoPad Engine. They ask for your Apple ID: some people use a second one for this.

## If it doesn't open

| Message | What to do |
|---|---|
| "Untrusted Developer" | Step 4 |
| "Developer Mode Required" | Step 5 |
| "Unable to Verify App" | Connect to the internet and open it again |
| "is no longer available" | The 7 days are over. Install it again |
