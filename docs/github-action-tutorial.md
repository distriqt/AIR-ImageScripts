# Tutorial: Automating AIR App Icons in Your Application Repository

This tutorial shows how to integrate the [`distriqt/AIR-ImageScripts`](https://github.com/distriqt/AIR-ImageScripts) GitHub Action into an Adobe AIR application repository so iOS and Android icon and launch screen assets are generated cleanly for packaging.

Because compiling an iOS `Assets.car` asset catalog requires macOS and Xcode (`actool`), running this action on GitHub's `macos-latest` runners lets your team generate production-ready icons and launch assets automatically—even if you develop on Windows or Linux.

## What You Will Set Up

- A clean repository layout separating raw source artwork (`resources/icons-src/`) from packaged application source (`src/`).
- Automated generation of:
  - `src/Assets.car` (compiled iOS asset catalog with light, dark, and tinted icons plus launch image)
  - `src/LaunchScreen.storyboardc/` (compiled iOS launch storyboard)
  - `src/icons/icon*.png` (classic AIR icons from `16×16` through `1024×1024`)
  - `src/res/mipmap-*/` (Android adaptive, themed monochrome, legacy, and round icons)
- A workflow tailored to how your team ships: generating icons during CI packaging, auto-opening a Pull Request when source icons change, or uploading downloadable artifacts on demand.

---

## 1. Organize Your Application Repository

Keep your raw icon source images outside `src/` (for example in `resources/icons-src/`) and generate the final assets directly into your application's `src/` directory:

```text
my-air-app/
├── .github/
│   └── workflows/
│       └── generate-icons.yml
├── resources/
│   └── icons-src/
│       ├── icon-foreground.png     # 1024×1024 transparent foreground layer
│       ├── icon-background.png     # 1024×1024 opaque background layer
│       ├── icon-monochrome.png     # 1024×1024 monochrome layer (Android themed / iOS tinted)
│       ├── icon-dark.png           # 1024×1024 iOS dark mode icon (optional)
│       └── launch.png              # 2400×2400 launch screen image (optional)
└── src/
    ├── Main.as
    ├── Main-app.xml
    ├── Assets.car                  # Generated
    ├── LaunchScreen.storyboardc/   # Generated
    ├── icons/                      # Generated
    └── res/                        # Generated (Android mipmap-* resources)
```

### Why keep `resources/icons-src/` outside `src/`?

1. **Cleaner packages**: When packaging with `adt` from `src/`, raw source artwork in `resources/icons-src/` is never accidentally bundled into your `.ipa`, `.apk`, or `.aab`.
2. **Safe output into `src/`**: The action stages all intermediate files and downloaded templates inside the runner's temporary directory (`$RUNNER_TEMP`), so `resources/icons-src/` is never modified and your existing files in `src/` (such as `Main.as`, `Main-app.xml`, and custom Android resources like `src/res/values/`) are preserved.

---

## 2. Prepare Your Source Images

Add your base PNGs to `resources/icons-src/`:

| File | Required | Recommended Size | Notes |
| --- | --- | --- | --- |
| `icon-foreground.png` | Yes* | `1024×1024` | Transparent background. Author at full framing—do **not** pre-pad the 18dp Android adaptive bleed; the generator applies it automatically. |
| `icon-background.png` | No | `1024×1024` | Edge-to-edge opaque background fill. Defaults to solid `color` (`none` unless specified). |
| `icon-monochrome.png` | No | `1024×1024` | Single-color transparent icon for Android themed icons and iOS tinted icons. Falls back to `icon-foreground.png`. |
| `icon-dark.png` | No | `1024×1024` | Dedicated iOS dark-mode icon. Falls back to compositing foreground over background. |
| `launch.png` | No | `2400×2400` | Custom launch image. If omitted, centered foreground over background is used. |

\* You can alternatively provide a single `icon.png` override if you do not use layered icons, though providing separate `icon-foreground.png` and `icon-background.png` layers gives much better Android adaptive icons.

> **Tip**: Keep key artwork inside the central circular safe zone (~8–10% inset from the edges of your `1024×1024` foreground) so circular launcher masks never clip your logo.

---

## 3. Configure Your AIR Application Descriptor

Update `src/Main-app.xml` so AIR picks up the generated icons, launch storyboard, and Android resources when packaging:

### Classic AIR Icons

```xml
<icon>
    <image16x16>icons/icon16x16.png</image16x16>
    <image29x29>icons/icon29x29.png</image29x29>
    <image32x32>icons/icon32x32.png</image32x32>
    <image36x36>icons/icon36x36.png</image36x36>
    <image40x40>icons/icon40x40.png</image40x40>
    <image48x48>icons/icon48x48.png</image48x48>
    <image57x57>icons/icon57x57.png</image57x57>
    <image58x58>icons/icon58x58.png</image58x58>
    <image60x60>icons/icon60x60.png</image60x60>
    <image72x72>icons/icon72x72.png</image72x72>
    <image76x76>icons/icon76x76.png</image76x76>
    <image80x80>icons/icon80x80.png</image80x80>
    <image87x87>icons/icon87x87.png</image87x87>
    <image114x114>icons/icon114x114.png</image114x114>
    <image120x120>icons/icon120x120.png</image120x120>
    <image128x128>icons/icon128x128.png</image128x128>
    <image144x144>icons/icon144x144.png</image144x144>
    <image152x152>icons/icon152x152.png</image152x152>
    <image167x167>icons/icon167x167.png</image167x167>
    <image180x180>icons/icon180x180.png</image180x180>
    <image512x512>icons/icon512x512.png</image512x512>
    <image1024x1024>icons/icon1024x1024.png</image1024x1024>
</icon>
```

### iOS Launch Storyboard

Inside `<iPhone><InfoAdditions>`:

```xml
<key>UILaunchStoryboardName</key>
<string>LaunchScreen</string>
```

When packaging for iOS with `adt`, make sure `Assets.car`, `LaunchScreen.storyboardc`, and `icons` from `src/` are included at the package root (for example `-C src Assets.car LaunchScreen.storyboardc icons`).

### Android Adaptive Resources

Add `<resdir>res</resdir>` to your application descriptor at the same level as `<android>` (outside the `<android>` node; see [Custom Resources](https://airsdk.dev/docs/tutorials/platform/android/custom-resources) for details).

```xml
<resdir>res</resdir>
```

Only add `android:roundIcon="@mipmap/icon_round"` to `<application>` in `<manifestAdditions>` if your brand requires a distinct circular icon; otherwise Android's adaptive icon handles circular masks automatically.

---

## 4. Choose Your Integration Workflow

Pick the workflow pattern that best matches how your team builds and packages your AIR app.

### Option A: Generate Icons During CI Build & Packaging (Recommended for CI/CD)

If your releases are built in GitHub Actions, you do not need to commit dozens of generated binary icon files to git. Commit only `resources/icons-src/`, generate the assets into `src/` right before packaging, and optionally ignore the generated paths in `.gitignore`:

```gitignore
# Generated AIR icon & launch assets
src/Assets.car
src/LaunchScreen.storyboardc/
src/icons/
src/res/mipmap-*/
```

#### Packaging directly on macOS

Add `distriqt/AIR-ImageScripts@v2` as a step before your AIR compilation and `adt` packaging commands:

```yaml
name: Build and Package AIR App

on:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: read

jobs:
  package-ios:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4

      - name: Generate AIR icons and launch assets
        uses: distriqt/AIR-ImageScripts@v2
        with:
          source-dir: resources/icons-src
          output-dir: src

      # Compile SWF and package IPA using your AIR SDK / apm / Ant / Gradle setup.
      # src/Assets.car, src/LaunchScreen.storyboardc, src/icons, and src/res
      # are now in place for adt.
      - name: Package iOS app
        run: |
          # Example:
          # adt -package -target ipa-app-store \
          #   -provisioning-profile "$PROVISIONING_PROFILE" \
          #   -storetype pkcs12 -keystore "$CERT_PATH" -storepass "$CERT_PASS" \
          #   build/MyApp.ipa src/Main-app.xml \
          #   -C build Main.swf \
          #   -C src Assets.car LaunchScreen.storyboardc icons
          echo "Run your compile and adt packaging steps here"
```

#### Sharing generated icons with Linux or Windows packaging jobs

If you package Android on `ubuntu-latest` or `windows-latest` and iOS on `macos-latest`, generate the icons once on `macos-latest`, upload only the generated files, and download them into `src/` in every packaging job:

```yaml
name: Build Mobile Releases

on:
  workflow_dispatch:

permissions:
  contents: read

jobs:
  generate-icons:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4

      - name: Generate AIR icons and launch assets
        uses: distriqt/AIR-ImageScripts@v2
        with:
          source-dir: resources/icons-src
          output-dir: src

      - name: Upload generated icon assets
        uses: actions/upload-artifact@v4
        with:
          name: app-icons
          path: |
            src/Assets.car
            src/LaunchScreen.storyboardc
            src/icons
            src/res
          if-no-files-found: error
          retention-days: 1

  package-android:
    needs: generate-icons
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Download generated icons into src/
        uses: actions/download-artifact@v4
        with:
          name: app-icons
          path: src

      - name: Package Android AAB/APK
        run: |
          # src/icons and src/res are now ready for adt
          echo "Run your Android adt packaging steps here"

  package-ios:
    needs: generate-icons
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4

      - name: Download generated icons into src/
        uses: actions/download-artifact@v4
        with:
          name: app-icons
          path: src

      - name: Package iOS IPA
        run: |
          # src/Assets.car, src/LaunchScreen.storyboardc, and src/icons are ready
          echo "Run your iOS adt packaging steps here"
```

---

### Option B: Auto-Update `src/` via Pull Request (Recommended for Teams & Windows/Linux Developers)

If developers build and test locally in IntelliJ IDEA, VS Code, or Animate—especially on Windows or Linux where `actool` is unavailable—commit the generated assets into `src/` automatically whenever someone updates `resources/icons-src/`.

Create `.github/workflows/generate-icons.yml`:

```yaml
name: Update App Icons

on:
  workflow_dispatch:
  push:
    branches: [main]
    paths:
      - 'resources/icons-src/**'

permissions:
  contents: write
  pull-requests: write

jobs:
  generate-icons:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4

      - name: Generate AIR icons and launch assets
        uses: distriqt/AIR-ImageScripts@v2
        with:
          source-dir: resources/icons-src
          output-dir: src

      - name: Create Pull Request with updated icons
        uses: peter-evans/create-pull-request@v7
        with:
          commit-message: 'chore(icons): regenerate AIR icon and launch assets'
          title: 'Update generated AIR icon and launch assets'
          body: |
            Regenerated `src/Assets.car`, `src/LaunchScreen.storyboardc`, `src/icons`, and `src/res` from `resources/icons-src`.
          branch: chore/update-app-icons
          delete-branch: true
          add-paths: |
            src/Assets.car
            src/LaunchScreen.storyboardc
            src/icons
            src/res
```

> **Repository setting required**: In GitHub, open **Settings → Actions → General → Workflow permissions** and enable **Allow GitHub Actions to create and approve pull requests**.

Because `distriqt/AIR-ImageScripts@v2` runs all intermediates in `$RUNNER_TEMP`, the Pull Request diff contains **only** the generated files under `src/`—never temporary build directories or caches inside `resources/icons-src/`.

#### Direct-commit variant (solo repos without branch protection)

If you prefer committing directly back to your branch instead of opening a PR, replace the `Create Pull Request` step with:

```yaml
      - name: Commit generated icons if changed
        run: |
          git config user.name "github-actions[bot]"
          git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
          git add src/Assets.car src/LaunchScreen.storyboardc src/icons src/res
          if ! git diff --cached --quiet; then
            git commit -m "chore(icons): regenerate AIR icon assets [skip ci]"
            git push
          fi
```

(This variant only requires `permissions: contents: write`.)

---

### Option C: Manual On-Demand Generation with Downloadable Artifact

If you want a zero-write-permission workflow that lets anyone regenerate icons and download them as a zip archive, copy [generate-icons.yml](../generate-icons.yml) to `.github/workflows/generate-icons.yml`:

```yaml
name: Generate App Icons

on:
  workflow_dispatch:
  push:
    paths:
      - 'resources/icons-src/**'

permissions:
  contents: read

jobs:
  generate-icons:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4

      - name: Generate AIR icons and launch assets
        id: icons
        uses: distriqt/AIR-ImageScripts@v2
        with:
          source-dir: resources/icons-src
          output-dir: src

      - name: Upload generated assets
        uses: actions/upload-artifact@v4
        with:
          name: app-icons
          path: |
            src/Assets.car
            src/LaunchScreen.storyboardc
            src/icons
            src/res
          if-no-files-found: error
          retention-days: 14
```

Run it from **Actions → Generate App Icons → Run workflow**, download the `app-icons` artifact, and extract it into `src/`.

---

## 5. Customizing the Action

### Action Inputs & Outputs

| Input | Default | Description |
| --- | --- | --- |
| `source-dir` | `resources/icons-src` | Source image directory, relative to the repository root or absolute |
| `output-dir` | `src` | Destination directory for generated assets (`Assets.car`, `LaunchScreen.storyboardc`, `icons/`, `res/`) |
| `asset-version` | `51.5` | `'51.5'` for AIR 51.5+ (`air_splash.imageset`), or `'legacy'` for earlier AIR SDKs |
| `foreground` | `icon-foreground.png` | Foreground layer image path relative to `source-dir` |
| `background` | `icon-background.png` | Background layer image path relative to `source-dir` |
| `monochrome` | `icon-monochrome.png` | Monochrome layer image path relative to `source-dir` |
| `icon` | `icon.png` | Main icon override image path relative to `source-dir` |
| `dark` | `icon-dark.png` | iOS dark-mode icon path relative to `source-dir` |
| `alt` | `''` | Optional iOS alternate icon path relative to `source-dir` |
| `launch` | `launch.png` | Optional launch screen image path relative to `source-dir` |
| `color` | `none` | Fallback background fill color accepted by ImageMagick (e.g. `'#1A2B3C'`) |

The action exposes one output:

- `output-dir`: Absolute path to the destination directory after generation and validation succeed.

### Targeting Earlier AIR SDKs (Before AIR 51.5)

```yaml
- uses: distriqt/AIR-ImageScripts@v2
  with:
    source-dir: resources/icons-src
    output-dir: src
    asset-version: legacy
```

### Multiple Apps or White-Label Flavors in One Repository

If one repository maintains multiple applications or white-label flavors (for example `resources/icons-src/lite` and `resources/icons-src/pro`), use a matrix strategy:

```yaml
jobs:
  generate-icons:
    runs-on: macos-latest
    strategy:
      matrix:
        flavor: [lite, pro]
    steps:
      - uses: actions/checkout@v4

      - name: Generate icons (${{ matrix.flavor }})
        uses: distriqt/AIR-ImageScripts@v2
        with:
          source-dir: resources/icons-src/${{ matrix.flavor }}
          output-dir: flavors/${{ matrix.flavor }}/src
```

---

## 6. Local Development Parity (macOS)

macOS developers with ImageMagick 7+ and Xcode installed can generate the exact same output locally using the `generateIcons` CLI:

```bash
generateIcons -s resources/icons-src -o src
```

Temporary build files are created in the system temp directory and removed on exit. If you run `generateIcons` locally, add the template cache folders to `.gitignore` so downloaded Xcode templates are not committed:

```gitignore
.air-icon-generation-assets-*/
```

---

## 7. Troubleshooting & Tips

- **`This action requires macOS with full Xcode installed`**: Ensure your job uses `runs-on: macos-latest` (or a specific macOS runner image such as `macos-15`). Linux and Windows runners cannot run `actool`.
- **`Source and output directories must not overlap`**: Keep `source-dir` and `output-dir` separate (such as `resources/icons-src` and `src`) so source artwork is not mixed with packaged outputs.
- **Custom Android resources in `src/res/`**: The action only overwrites generated files under `src/res/mipmap-*/` and replaces `src/LaunchScreen.storyboardc/`. Custom files such as `src/res/values/strings.xml` or `src/res/drawable/` are left untouched.
- **Version pinning**: `@v2` automatically receives compatible `v2.x` updates. For strict reproducibility, pin to a specific release tag (such as `distriqt/AIR-ImageScripts@v2.2`) or commit SHA.
