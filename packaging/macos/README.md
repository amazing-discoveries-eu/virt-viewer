# macOS releases

The `Release macOS` workflow builds an Apple Silicon Remote Viewer app with
SPICE and VNC, signs and notarizes the app and DMG, and publishes the DMG as a
GitHub release for macOS 15 or newer. The app does not include the separate libvirt-based
`virt-viewer` executable.
The bundled GnuTLS uses macOS's `/etc/ssl/cert.pem` trust bundle; it does not
automatically include additional user-installed Keychain certificates.

The app registers `.vv` files and the `application/x-virt-viewer` MIME type.
After the app has been started once (or moved to `/Applications`), Finder and
browsers that honor the MIME type, such as Safari, open Proxmox SPICE consoles
automatically. Browsers that save the download without an extension need
"Open With" once, or `open -a RemoteViewer --args /path/to/connection.vv`.

Run the workflow manually to release the current `meson.build` project version.
It also runs after a version change on `master`, including changes made by the
GitLab synchronization workflow. The release tag is `macos-v<version>`; an
existing release is not overwritten. The version must contain two or three
numeric components, as required by the app bundle metadata.

The following GitHub Actions secrets must be available to this repository:

* `APPLE_CERTIFICATE`: Base64-encoded Developer ID Application `.p12`.
* `APPLE_CERTIFICATE_PASSWORD`: password for the `.p12`.
* `APPLE_SIGNING_IDENTITY`: Developer ID Application signing identity.
* `APPLE_API_KEY_ID`, `APPLE_API_PRIVATE_KEY`: App Store Connect team API key.
  The private key can be PEM or Base64.

Set `APPLE_ISSUER_ID` as an Actions variable (or secret). The API key must have
permission to submit software for notarization.
Each release also includes third-party source URLs and Homebrew formula
references in `ThirdPartySources.json`. The app contains the corresponding
installed formula recipes and available license files.
