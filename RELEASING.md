# Releasing a new version

The process for cutting a release of Markdown Calendar.

## 1. Decide the version number

Use [semantic versioning](https://semver.org). For a teacher-facing app, the practical rules are:

- **Patch** (1.0.0 → 1.0.1): bug fixes only, no new features
- **Minor** (1.0.0 → 1.1.0): new features, no breaking changes to file format
- **Major** (1.0.0 → 2.0.0): breaking changes (e.g. front matter field names changed)

## 2. Bump the version in three places

```bash
# In make-app.sh
VERSION="1.0.1"

# In make-dmg.sh
VERSION="1.0.1"
DMG_NAME="${APP_NAME}-${VERSION}.dmg"
```

The version also appears in `make-app.sh` as `CFBundleShortVersionString` in the Info.plist it generates — same VERSION variable, so updating it in one place handles both.

Commit the version bump:

```bash
git add make-app.sh make-dmg.sh
git commit -m "Bump version to 1.0.1"
git push
```

## 3. Tag and push

```bash
git tag v1.0.1
git push origin v1.0.1
```

The `v` prefix matters — convention here is "release tag is `v<version>`, the version inside files is just `<version>`".

## 4. Build locally

```bash
./make-app.sh
./make-dmg.sh --pretty
```

Output: `MarkdownCalendar-1.0.1.dmg` in the project root.

## 5. Test the .dmg yourself

Before publishing:

1. Eject any previously-mounted version of the disk image
2. Move the previous `.app` out of `/Applications` (or to Trash)
3. Double-click the new `.dmg`, drag-install, eject
4. Launch from Spotlight — should work first time
5. Open a folder of `.md` files — should populate
6. Tap through Calendar, Week, Timeline views — no crashes
7. Check the menu-bar tray shows today's entries

If anything breaks, fix it, bump the patch number, redo from step 2. Don't release a broken build.

## 6. Create the GitHub Release

On github.com:

1. **Releases** tab → **Draft a new release**
2. **Choose a tag** dropdown → pick `v1.0.1` (the one you just pushed)
3. **Release title**: `Markdown Calendar 1.0.1`
4. **Description**: a brief changelog. Convention:

   ```markdown
   ## What's new
   - Feature: …
   - Fix: …

   ## Install
   Download `MarkdownCalendar-1.0.1.dmg` below. See the [README](https://github.com/YOUR-USERNAME/markdown-calendar#download) for first-launch instructions.
   ```

5. **Attach binaries**: drag `MarkdownCalendar-1.0.1.dmg` into the upload area at the bottom of the form. Wait for the upload to finish.
6. **Publish release**

## 7. Verify the URL works

```
https://github.com/YOUR-USERNAME/markdown-calendar/releases/latest/download/MarkdownCalendar-1.0.1.dmg
```

GitHub aliases this URL to whatever the most recent release's matching asset is, so the link on `jrowing.com/resources/markdown-calendar.html` keeps working without any edits.

If the URL ever 404s after a release, check:
- The asset filename matches `MarkdownCalendar-<VERSION>.dmg` exactly
- The release isn't marked as a "pre-release" (those don't count as `latest`)

## 8. Update jrowing.com (only if download URL or version number is referenced)

The download URL on the resource page uses the `latest` alias so it auto-updates, but if you've changed the asset filename pattern, edit `resources/markdown-calendar.html` and push.
