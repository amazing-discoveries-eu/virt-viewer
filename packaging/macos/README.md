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

Run the workflow manually to release the current `meson.build` project version.
It also runs after a version change on `master`, including changes made by the
GitLab synchronization workflow. The release tag is `macos-v<version>`.
Use the manual `replace_release` option to build and archive the signed,
notarized replacement assets in GitHub Actions. This leaves the current release
and tag available while a maintainer prepares the replacement for publication.
The version must contain two or three numeric components for the app bundle metadata.

The workflow builds a decoder-only, LGPL FFmpeg (H.264, VP8, VP9, MJPEG) from the
Homebrew source version and removes libraries that are no longer referenced.
Each release also includes third-party source URLs and Homebrew formula
references in `ThirdPartySources.json`. The app contains the corresponding
installed formula recipes, available license files and the SPDX license texts.
