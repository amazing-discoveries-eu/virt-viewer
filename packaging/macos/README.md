# macOS releases

The `Release macOS` workflow builds an Apple Silicon Remote Viewer app with
SPICE and VNC, signs and notarizes the app and DMG, and publishes the DMG as a
GitHub release for macOS 15 or newer. The app does not include the separate libvirt-based
`virt-viewer` executable.
The bundled GnuTLS uses macOS's `/etc/ssl/cert.pem` trust bundle; it does not
automatically include additional user-installed Keychain certificates.

The app registers `.vv` files and the `application/x-virt-viewer` MIME type.
Open a downloaded connection file from Finder or run
`open -a RemoteViewer /path/to/connection.vv`. Each connection opens in its
own process, including when a session is already running.

The release workflow runs after the GitLab sync changes tracked files on
`master`, after a direct project version change, or on manual dispatch. It
builds the selected commit and skips commits already published for macOS.

GitHub release tags and DMG filenames use a revision per upstream version,
starting with `macos-v11.0-1` for version `11.0`. The app uses the Meson
version and a numeric build number derived from the workflow run number.
Each successful build archives the notarized DMG and source manifest before
publishing them to GitHub Releases. The manual `replace_release` option
prepares a replacement for a legacy unnumbered release as an Actions artifact.

The workflow builds a decoder-only, LGPL FFmpeg (H.264, VP8, VP9, MJPEG) from the
Homebrew source version and removes libraries that are no longer referenced.
Each release also includes third-party source URLs and Homebrew formula
references in `ThirdPartySources.json`. The app contains the corresponding
installed formula recipes, available license files and the SPDX license texts.
