# Contributing

Thank you for helping. Small, focused pull requests are the easiest to review.

1. For anything large, open an issue first so we can agree on the direction.
2. Build and try your change:

   ```bash
   swift build                                 # quick compile check
   scripts/build.sh release --install --run    # builds, installs and opens the app
   ```

   The second command replaces the copy of Parley in `/Applications`. See
   [Code signing and permissions](README.md#code-signing-and-permissions) if macOS
   asks for Accessibility again after every build.
   For a change to the pill, `swift run Parley --render build/images` draws the README demo.
3. Describe what changes for the person using the app.

There are no automated tests yet, so say in the pull request what you tried by
hand and in which apps. Adding tests is a welcome contribution.

## House rules

- **Audio stays on the Mac.** Speech recognition runs on the device. Nothing may
  send a recording anywhere.
- **Say what leaves the Mac.** If a change sends or stores something new, update
  the privacy section of the [README](README.md#privacy-what-leaves-your-mac).
- **Only touch your own text.** Live text may change only what Parley typed and
  has just checked. Otherwise it uses the caption.
- **Colours come from the theme.** Use `Theme.accent`, never a fixed accent colour,
  and add `.themed()` to the root of a new window.
- **Credit what you add.** List new libraries and models in
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), with their licenses.
- **Your own work.** Only contribute code, images and sounds you may release
  under MIT.

By contributing, you agree that your work is released under the
[MIT License](LICENSE).
