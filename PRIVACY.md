# Octerm Mobile privacy policy

Last updated: 30 December 2026

Octerm Mobile is an SSH client. It has no account, no ads and no analytics, and the developer
receives no data from it.

## What stays on your phone

Servers, keys, passwords, saved commands, trusted server keys and session history are stored only
on your phone, in the app's private folder, encrypted with ChaCha20-Poly1305 under a key held in the
Android Keystore. Removing the app removes them.

## What leaves your phone, and where it goes

- **SSH and SFTP connections** go straight to the servers you add, and nowhere else.
- **Cloud sync** is off until you turn it on. It talks only to a sync server that you run in your
  own Cloudflare account, set up from Octerm on your computer. Every item is encrypted on the phone
  before it is sent; the sync server stores ciphertext it cannot read, plus each device's name.
- **Files** you upload or download move between your phone and your server only.
- **Update checks** ask Google Play whether an update is available. Octerm saves the last
  version it announced only on your phone so you see the reminder once per release.

## Permissions

| Permission | Why |
| --- | --- |
| Internet | Connecting to your servers and your own sync server |
| Storage (Android 10 and older only) | Optional: lets SFTP read and write shared storage. Newer Android versions use Octerm's own folder and the system file picker, which needs no permission |
| Notifications and foreground service | A quiet notification keeps open sessions alive while the app is in the background |
| Biometric | Optional app lock with your fingerprint |
| Camera | Optional: scanning the pairing QR code; the picture is never stored or sent |

## Contact

Questions about this policy: open an issue in the project's repository.
