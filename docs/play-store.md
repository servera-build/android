# Google Play

What the store shows, what its forms ask, and how a version gets there. Kept here so that a release does not start
from a blank page. Nothing in it is live until it is sent for review in the Play Console.

## Listing

- **Name (30):** Servera
- **Short description (80):** Your own servers in your pocket: deploys, logs, databases and alerts.
- **Category:** Tools. **Tags:** developer tools
- **Price:** free, no ads, no purchases
- **Website:** https://servera.build · **Support:** https://servera.build/support
- **Privacy policy:** https://servera.build/privacy

**Full description (4000):**

> Servera is the open-source platform you run on your own servers to deploy apps, databases and functions. This
> app is its companion: scan the code your dashboard shows, and everything the dashboard has is with you.
>
> • Projects and their services on a canvas, as the dashboard draws them
> • Deploys and their logs, live. Redeploy, roll back or stop with your fingerprint
> • Metrics, databases, variables, backups and settings
> • A terminal into a container, and the code of a function
> • Notifications for failed deploys, crashes and servers that go offline, sealed so that only your phone can read them
> • A deploy you start is followed in a notification until it is live
> • A status widget for your home screen
> • Approve servera login on a computer with the code it shows
>
> The app needs a Servera installation (servera.build). Without one, Try the Demo shows you around.
>
> It talks only to your installation, and to the project's notification relay when you turn notifications on. No
> analytics, no ads. The code is open: github.com/servera-build/android

## Pictures

In `docs/play-store/`, made by `scripts/store-pictures.py` from the demo:

| File | Size | For |
|---|---|---|
| `icon-512.png` | 512 × 512 | the icon |
| `feature-1024x500.png` | 1024 × 500 | over the listing |
| `phone/*.png` | 1440 × 2560 | phones |
| `tablet/*.png` | 2560 × 1440 | tablets, 7 and 10 inches |

To make them again: run the **Test build** workflow with "Also take the screens" on, download its `pictures`, and
run `python3 scripts/store-pictures.py <pictures>/store` (it needs Pillow).

## Forms (App content)

- **App access:** all of it can be used without an account. Instructions: `On the first screen tap "Try the Demo". It
  is a sample installation built into the app, with every screen; it needs no account and no network. What would change
  something answers "This is a demo: nothing in it changes."`
- **Ads:** none. **Target audience:** 18 and over (a tool for people who run servers; not for children).
- **Content rating:** utility; no to every question. **News, health, finance, government:** no.
- **Account creation:** the app makes no accounts. They live on the user's own installation.
- **Data safety:** collected: **Device or other IDs** (the Firebase installation id and the relay's grant). Not shared,
  encrypted on its way, optional, for app functionality; it can be deleted by turning notifications off. Nothing else:
  projects, logs and names travel between the phone and the user's own installation, and notifications pass
  sealed end to end, which the form does not count.
- **Foreground service, data sync:** *upload or download*. `Downloads a backup the user asked for, and follows a deploy the
  user started, while the app is in the background. The user starts each by a button and sees it in a notification with
  its progress. Interrupted, the download has to begin again, and the user is not told whether the deploy went live.` It
  wants a link to a video that shows a person starting each: the **Test build** workflow with "Also film" on makes it
  (`film.mp4`, from `.github/scripts/film.sh`), and it goes on YouTube, unlisted.

The forms are the publisher's word to Google: read them against the version that is sent.

## A version

1. Raise `versionCode` (every upload needs a higher one) and `versionName` in `app/build.gradle.kts`, and merge.
2. Run the **Release build** workflow on `main`. It has the project's Firebase values and builds the bundle
   without a signature.
3. Download its `release` and sign the bundle on the computer that has the upload key:

   ```sh
   scripts/sign-release.sh <folder>/bundle/release/app-release.aab
   ```

   The key is in `~/.servera-android/upload.jks`, its password beside it. Neither goes into the repository, a workflow or
   a chat. Google signs what phones get with a key of its own (Play App Signing), so a lost upload key can be replaced
   in the Play Console; keep a copy all the same.
4. Upload the signed bundle in the Play Console: first **Closed testing**, later **Production**.

A copy from the store and a test build are signed with different keys, so one has to be removed before the other can be
installed.

## The first time

A personal developer account made after 13 November 2023 has to run a closed test with **at least 12 testers who
stay in it for 14 days in a row** before it can ask for production
([Google's rules](https://support.google.com/googleplay/android-developer/answer/14151465)). An answer to that usually
takes up to seven days more. Ask for more than 12: who leaves does not count.
