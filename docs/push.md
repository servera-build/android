# Notifications

An installation tells this phone what happened as it tells an iPhone
([ADR 0077](https://github.com/servera-build/servera/blob/main/docs/adr/0077-phone-notifications.md),
[ADR 0139](https://github.com/servera-build/servera/blob/main/docs/adr/0139-android-notifications-through-firebase.md)): it seals
a notification for a key only the phone has, and hands it to the project's
[relay](https://github.com/servera-build/push), which passes it on to Firebase Cloud Messaging (FCM). Neither
the relay nor Google can read it, and the installation does not know what kind of phone it is for.

## How one comes

1. The person turns it on in **Settings → Notifications**. Only then `FirebaseTransport` registers the phone with
   Google, which knows it by its **Firebase installation id** (FID). The registration tokens of older guides are
   on their way out, and the manifest turns them off.
2. `PushRegistry` asks the relay for a grant with `{"app": "android", "fid": "…"}`, makes a key for this
   installation, and gives the installation the grant and the public key.
3. What the installation seals arrives as a **data message**: `e` the sealed bytes in base64, `i` the installation.
   Android shows nothing of it. `PushService` hands it to `PushNotices.arrived`, which opens it and shows it in the
   app's own words and channels. One that does not open says "New notification".
4. Google may give the phone another id. `onRegistered` tells the relay, and what could not be told is tried
   again when the app is next opened.
5. With the last installation's notifications turned off, the phone leaves Google's service again.

The key for each installation is sealed by the Keystore. HPKE is DHKEM(X25519, HKDF-SHA256), HKDF-SHA256 and
ChaCha20-Poly1305 with the info `servera push v1`, tested against RFC 9180's own vectors.

Following a deploy that was begun on the phone needs none of this: the app asks the installation itself
(`DeployFollower`), for up to an hour and less often the longer it takes.

## The Firebase project

A build is given its project by three environment variables. They are in every copy of the app, so they are no
secret, but a fork needs its own, with a relay of its own that has the project's service account.

| Variable | In `google-services.json` |
|---|---|
| `FIREBASE_APP` | `client[].client_info.mobilesdk_app_id`, such as `1:123456789:android:abc` |
| `FIREBASE_PROJECT` | `project_info.project_id` |
| `FIREBASE_KEY` | `client[].api_key[].current_key` |

Without them the app builds as well, `PushRegistry.possible` is false, and Settings shows no switch it could not
keep. The Gradle plugin of Firebase is not used, and neither is Analytics. A test looks that Google is asked for nothing
before the person turns notifications on, and that no library reports its use.

## Trying it

**On an emulator,** the Test build workflow with "Also receive notifications" on goes the whole way
(`.github/scripts/notify.sh`): it starts the newest Servera beside the emulator, connects the app to it, turns
notifications on, and lets services crash while the app is open, away, ended, and the phone in Doze. Each has to come
through the relay and Google. It then opens one, turns them off, and looks that nothing comes any more. With the number
of an earlier run as "app" it tries that run's app and builds none. Run it after changing anything here or in the relay.

A debug build shows what notifications look like with
`adb shell am start -n build.servera.app/.MainActivity --ez demo true --es show notices`.

**On real phones,** Xiaomi, Huawei, Samsung and others may stop an app that was swiped away or that their battery
saver picked. What is urgent wakes a sleeping phone, but nothing reaches an app that was stopped by force until it is
opened again. Where Android itself says that the app may not run in the background, Settings says so and leads to the
phone's page for it. Try it with the screen off, the battery saver on and the app swiped away.

A phone without Google's services gets none. Another carrier (UnifiedPush, say) would be another `PushTransport` and
another kind of address at the relay.
