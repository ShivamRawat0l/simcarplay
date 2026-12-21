# Running Asteride's CarPlay in the simulator

For the Asteride iOS team. Assumes simcarplay is installed (`./install.sh` in this repo) and you
have access to the `asterideapp/asteride-v3` repo and the team's local `.env` files.

The CarPlay code is on the **`AT3-997-Carplay`** branch (not merged into `dev` yet). That branch already
has the CarPlay scene in `ios/asteride/Info.plist` and `com.apple.developer.carplay-maps` in
`ios/asteride/asteride-Debug.entitlements`, so nothing needs changing for the simulator.

## 1. Check out the branch in its own folder

A worktree keeps your main checkout and its uncommitted work untouched:

```bash
cd ~/Developer/asteride-v3 && git fetch origin && git worktree add -b AT3-997-Carplay ../asteride-v3-carplay origin/AT3-997-Carplay
```

(Or just `git checkout AT3-997-Carplay` in a clean checkout.)

## 2. Copy your local config files

They're git-ignored, so a new worktree doesn't have them:

```bash
cd ~/Developer/asteride-v3 && for f in .env .env.development .env.production ios/.xcode.env.local web/.env; do cp -p "$f" "../asteride-v3-carplay/$f"; done
```

## 3. Install dependencies

As in the repo's CLAUDE.md:

```bash
cd ~/Developer/asteride-v3-carplay && nvm use && corepack enable && ./scripts/setup.sh
```

```bash
cd ~/Developer/asteride-v3-carplay/ios && LANG=en_US.UTF-8 pod install
```

(`pod install` stops with an encoding error if your shell isn't UTF-8, hence `LANG`.)

## 4. Start Metro and keep it running

```bash
cd ~/Developer/asteride-v3-carplay && yarn start
```

## 5. Create a high-resolution CarPlay simulator (once)

```bash
simcarplay hd --runtime 27.2
```

This creates **iPhone 18 Pro (CarPlay HD)**, whose CarPlay screen is 1920×1080 @2x instead of the
blurry 720×480. Use it as the simulator below.

## 6. Build and run on that simulator

Open `ios/asteride.xcworkspace` in Xcode, choose the **asteride-dev** scheme and the
**iPhone 18 Pro (CarPlay HD)** simulator, and press Run. Or from Terminal:

```bash
cd ~/Developer/asteride-v3-carplay/ios && xcodebuild -workspace asteride.xcworkspace -scheme asteride-dev -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 18 Pro (CarPlay HD)' -derivedDataPath build build
```

```bash
xcrun simctl install "iPhone 18 Pro (CarPlay HD)" ~/Developer/asteride-v3-carplay/ios/build/Build/Products/Debug-iphonesimulator/asteride.app
```

## 7. Turn on CarPlay

```bash
simcarplay on "iPhone 18 Pro (CarPlay HD)" --launch com.asteride.ios
```

Click **Asteride** on the CarPlay home screen. With no ride running it shows *"You are not part of
any ride. Start a ride on your phone."* Start or join a ride in the app on the simulator's phone
screen to see the map and riders in CarPlay. Use Xcode's *Debug → Simulate Location* (or
`xcrun simctl location booted set <lat>,<lon>`) to move the rider.

## Real iPhones

Running CarPlay on a real iPhone (with Apple's CarPlay Simulator app or a car) needs Apple to grant
the CarPlay Navigation entitlement to team `LV23J6WQ3Z` and enable it on the `com.asteride.ios` App
ID. The simulator doesn't need this.
