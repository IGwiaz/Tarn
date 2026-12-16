# Tarn

A sound and frequency app tuned to A = 432 Hz, with singing bowls, guided journeys, and water, sand and orbit visuals drawn from the sound. It runs on Android, Mac, Windows, in Docker, and in a browser. Everything works offline.

## Get it

Open **Releases** on the right and take the newest:

| For | File | First time |
|---|---|---|
| Android 10 or newer | `Tarn.apk` | Open it on the phone and allow the install |
| Mac, macOS 12 or newer | `Tarn-Mac.zip` | Unzip, move Tarn to Applications, open it once, then choose Open Anyway in System Settings, Privacy and Security |
| Windows 10 or 11, 64-bit | `Tarn.exe` | Choose More info, then Run anyway |
| Docker | `docker-compose.yml` | `docker compose up -d`, then open http://localhost:8432 |

After that, **Settings, Version, Check for updates** keeps the apps current. The Docker version updates itself.

## Change it

`app/index.html` is the whole app. Change that file on `main` and every version is rebuilt, tested and published.

| Folder | What it is |
|---|---|
| `app` | The app, its fonts and its web icons |
| `android`, `windows`, `mac`, `docker` | The thin wrapper for each |
| `tools` | Puts the version number and update address into the page |
| `tests` | What every change must pass before it is published |

- `NOTES.txt` is shown beside the Update button. Write what is new there.
- `VERSION` is the first part of the version number. The build number is added by itself.
- `SHELL_VERSION` goes up by one only when a wrapper changes in a way people need. The Update button then offers the full download.

## How updates work

The Update button reads `version.json` from this project's web page, fetches the new page, checks its size and SHA-256, and restarts. If an update does not start, the app goes back to the version it was installed with. The apps contact nothing else, and only when the button is pressed.

## Credits

Some presets follow recipes shared by the SBaGen community, credited in the app. The Commissioner and Roboto Flex typefaces are under the SIL Open Font License, included in `app/fonts`.
