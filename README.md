# CalcVault: calculator with a secret vault

All files sit together in one folder, with no subfolders, so they upload to GitHub easily.

## Steps
1. On GitHub, create a new **Private** repository, then click **"uploading an existing file"**.
2. Select **all the files** in this folder and drag them in (no folders needed). Then click **Commit changes**.
3. On codemagic.io: **Add application → GitHub → your repo**, then **Start new build** and choose **CalcVault IPA**.
4. When the build finishes, download **CalcVault.ipa** from **Artifacts** and install it with Sideloadly.

`prepare.sh` creates the Xcode folders automatically during the build, so you don't need to do anything.

## How to use the app
- First launch: set a secret code (4–8 digits).
- To open the vault: type your code on the calculator and press **=**.
- Leaving the app locks it automatically.
