# One-time setup

1. **Create the repository.** On GitHub, choose New repository, name it `tarn`, and set it to **Public**. The Update button needs a public project, and so do free web pages. Do not add a README.
2. **Turn on the web page.** Settings, Pages, and under Source choose **GitHub Actions**.
3. **Add the Android key.** Settings, Secrets and variables, Actions, New repository secret. Add two:
   - `TARN_KEYSTORE`: the single long line in `android-key.txt` from your private file
   - `TARN_KEYSTORE_PASSWORD`: the password in the same file
4. **Put the files in**, on the `main` branch. The first build starts by itself under the Actions tab.
   If it stops at the very end about Pages, do step 2 and press Re-run failed jobs.
5. **Docker only:** after the first build, open your profile, Packages, `tarn`, Package settings, and make it Public.

The key must never go into the repository itself. Anyone holding it could make an app your phone accepts as a Tarn update.
