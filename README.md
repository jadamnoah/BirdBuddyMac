# Bird Buddy for Mac (unofficial)

A native macOS SwiftUI app to view your Bird Buddy smart feeder, like the
iPhone app: live streaming, feeder status, the postcard feed with species
identification, collecting visits, your species collections with photos
and video, and new-visitor notifications.

Bird Buddy has no official Mac or web app, so this uses the same
undocumented GraphQL API as the phone app. It is unofficial and not
affiliated with Bird Buddy; if they change the API, it may break.

## Build & run (no Xcode needed)

You only need Apple's Command Line Tools (`swift`); full Xcode is **not**
required. (The code deliberately avoids SwiftUI's `@State`, whose macro
plugin ships only with Xcode and fails under Command Line Tools alone.)

```sh
git clone https://github.com/jadamnoah/BirdBuddyMac.git
cd BirdBuddyMac
chmod +x build-app.sh "Build BirdBuddyMac.command"   # once, after cloning
./build-app.sh        # builds BirdBuddyMac.app (ad-hoc signed)
open BirdBuddyMac.app
# or, without packaging an app bundle:
swift run
```

Or double-click **`Build BirdBuddyMac.command`** in Finder — it builds
the app and opens it. If macOS blocks it with "Apple could not verify…"
(Gatekeeper, because the download isn't notarized), either allow it under
System Settings → Privacy & Security → **Open Anyway**, or clear the
quarantine flag in Terminal:

```sh
xattr -dr com.apple.quarantine BirdBuddyMac
```

Then sign in with your Bird Buddy **email and password** (Apple/Google
sign-in won't work — the unofficial API only supports password login).
Optional: drag `BirdBuddyMac.app` to `/Applications` so it's in
Launchpad/Dock like a normal app.

Requires macOS 14 or later (built/tested target: Apple silicon; the Swift
package also builds for Intel Macs).

## What it does

- **Feed** — newest postcards first. New visitors are auto-identified
  (species + photos/video, like the phone app; up to 10 per refresh, the
  rest get an "Identify" button), with a **Collect** button to add the
  visit to your collections. Collected postcards and other activity
  (unlocks, mystery visitors, likes, invitations) show as cards too.
  "Load older" pages back through history.
- **Live** — watch your feeder's camera live (HLS). Waking the feeder
  can take up to a minute. Bird Buddy allows **one live session per
  account**, so close the phone app if the stream won't start; the feeder
  **doesn't record postcards while streaming**, and streaming uses
  battery, so it **stops automatically after 5 minutes** (countdown shown
  on the video). Leaving the Live tab, signing out, or quitting also
  stops the stream.
- **New-visitor notifications** — a macOS notification (with the bird's
  photo when available) when a new postcard arrives while the app is
  running. Toggle with the bell in the toolbar or in the menu-bar
  popover; macOS asks permission the first time. Postcards already in
  the feed at launch don't notify — only new arrivals during the
  5-minute polling.
- **Collections** — grid of species with cover photo, visit count, and
  last-seen date (mystery visitors included); click one for its full
  photo/video grid.
- **Feeder** — name, state, battery %/charging, food level, Wi-Fi signal,
  temperature, audio setting, power profile, firmware.
- Click any photo to enlarge it; videos play in-app.
- **Menu bar icon** — feeder battery/food, latest visitor, and new
  postcard count at a glance, with Open/Refresh/Quit.
- Refresh with the toolbar button or ⌘R; auto-refreshes every 5 minutes.
  The toolbar shows when data was last updated.

## Privacy / credentials

- Your password is sent only to Bird Buddy's sign-in endpoint over HTTPS
  and is **never stored**.
- Only the refresh token is kept, in your macOS **Keychain**, so you stay
  signed in between launches. Sign out (person icon, top right) deletes it.
- Note: identifying a postcard triggers the same AI inference the phone
  app runs. On free accounts that analysis happens on demand, so opening
  the feed may use an analysis the way tapping "identify" on your phone
  would.

## Limitations

- **Live streaming is one session per account** and the feeder doesn't
  record postcards while streaming; sessions auto-stop after 5 minutes
  to save battery. A feeder that's asleep, offline, or updating firmware
  can't stream until it wakes up.
- Unofficial, undocumented API: it can change or break without notice.
- Media URLs from Bird Buddy are signed and expire after about a day;
  if old photos stop loading, hit refresh.
- Read/collect only: feeder settings (audio, power profile, firmware
  updates, invitations) still live in the phone app.

## How it works / attribution

Swift Package, no third-party dependencies: SwiftUI + AVKit + URLSession +
UserNotifications + Keychain (Security framework). The GraphQL documents
in `Sources/BirdBuddyMac/Queries.swift` and the auth flow (emailSignIn,
refresh-token exchange, retry once on `AUTH_TOKEN_EXPIRED_ERROR`) are
copied/adapted from **pybirdbuddy** by Joe Hansche
(https://github.com/jhansche/pybirdbuddy), released under the MIT No
Attribution license (MIT-0). The livestream ("watching" session) protocol
and its GraphQL documents are from **birdbuddy-livestream** by barloew
(https://github.com/barloew/birdbuddy-livestream), released under the MIT
license. Thanks to both projects for mapping the API.

## Troubleshooting

- **"swift: command not found"** — install Command Line Tools:
  `xcode-select --install`, then double-click the `.command` again.
- **Sign-in fails** — double-check the email/password in the phone app;
  accounts created with Apple/Google sign-in need a password account
  (you can create one and invite it to your feeder from the phone app).
- **App won't open / "could not verify"** — it's ad-hoc signed, not
  notarized. Allow it under System Settings → Privacy & Security →
  Open Anyway, or run `xattr -dr com.apple.quarantine BirdBuddyMac` in
  Terminal.
- **Session expired** — sign in again; the Keychain token is replaced.
- **Live stream won't start** — close the Bird Buddy phone app completely
  (one live session per account), check the feeder's Wi-Fi signal on the
  Feeder tab, and try again. A sleeping feeder can't stream.
- **No notifications** — check the bell toggle in the toolbar, and macOS
  System Settings → Notifications → Bird Buddy.
