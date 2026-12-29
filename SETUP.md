# Build AI Meter from source

Use Xcode 15 or later on macOS. AI Meter targets macOS 13 Ventura and later and uses only Apple frameworks. The checked-in project builds without XcodeGen.

## Run in Xcode

1. On GitHub, select the branch you want to test, choose **Code → Download ZIP** and unzip it. If you already have a checkout, use that folder.
2. Quit any running copy of AI Meter so you only see one menu bar item.
3. Open `ClaudeMeter/AIMeter.xcodeproj`, select **AIMeter** and **My Mac**, then press **⌘R**.
4. Click the menu bar item to see usage. If you need to connect Claude Code or Codex, follow the [sign-in instructions](README.md#get-started).

## Test and build from Terminal

From the repository root, run the offline tests. They use sample responses and temporary storage. They don’t launch the app, read Keychain or contact the providers.

```sh
cd ClaudeMeter
xcodebuild -project AIMeter.xcodeproj -scheme AIMeter -destination 'platform=macOS' test
```

From the same `ClaudeMeter` directory, build a universal release for Apple silicon and Intel.

```sh
xcodebuild -project AIMeter.xcodeproj -scheme AIMeter -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build \
  ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build
```

To use this build outside Xcode, quit AI Meter and copy `build/Build/Products/Release/AI Meter.app` to **Applications**. Open it from there.

## Change the Xcode project

Edit `ClaudeMeter/project.yml` for project settings and target membership. After changing it or adding or removing Swift files, run `xcodegen generate` from the directory containing `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen) installed. Include any changes to the project and shared scheme in your pull request.
