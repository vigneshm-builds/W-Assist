# Deadline Radar

An Android app that finds the deadlines in WhatsApp class groups and mails,
keeps them in one list and reminds you before they are due. It understands
English and Tanglish.

- Reads new messages by itself from the groups you choose, and important mails.
- You choose the apps it reads: WhatsApp, Instagram, mail, or any other. What is
  off is dropped unread, except to look for whom you chose to be woken for, and
  to keep the history if you turn it on.
- History, off until you turn it on: the notifications of all apps, by time and
  by app, to find what you missed. It stays on the phone and is deleted after 7
  days, or 30 if you choose so. One-time codes it recognises are not kept.
- Important people, mails or words can wake you: they ring, vibrate or both.
  Nothing of such a message is shown on the lock screen.
- An alarm for a deadline you must not miss, only when you set one: it rings or
  just vibrates until you stop it.
- Light and dark look.
- Moves a date when the group moves it, shows who said so, and can undo it.
- Reads the text in photos of notices.
- Lists everything in a chat that names a coming day or time, also when the
  notice goes over several lines.
- Learns from what you remove and keep, also names: remove two messages about
  one company or event and later ones are left out, tap Important on one and it
  counts in every group. You can read and forget each thing it learned.
- After 20 choices a small model on the phone marks what is probably not for
  you. It stays listed and reminds you, and one tap puts a wrong mark right.
- Shows the next deadlines on the home screen, and what changed while you were
  away.
- Writes what is due as one message for the class, which you check and send.
- Saves everything to a file and restores it, for a new phone.
- Free, without an account. Chats and mails never leave the phone. The internet
  is only used to look for a new version of the app and to download it.

## Get it

Open the [newest release](https://github.com/Vignesh150606/W-Assist/releases/latest)
on an Android phone (8.0 or later) and tap `DeadlineRadar.apk`. After that the
app finds its updates itself.

## What is where

| Folder | What it holds |
| --- | --- |
| [`app`](app) | The Android app, made with Flutter |
| [`packages/deadline_engine`](packages/deadline_engine) | Reads messages and works out the deadlines (plain Dart) |
| [`docs`](docs) | The design and the plans |
| [`spikes`](spikes) | An early test of what a phone allows |

## Build it

You need Flutter 3.50 or later.

```
cd packages/deadline_engine && dart test
cd ../../app && flutter test
flutter build apk --release --target-platform android-arm,android-arm64
```

## Release a new version

1. Raise `version` in `app/pubspec.yaml`, both parts: `0.2.0+2` to `0.3.0+3`.
2. Commit and push to `main`.
3. `bash tool/release.sh "What is new, a line each"`

The script tests, builds and publishes. Every phone looks when the app is
opened and about every 30 minutes, and tells its owner. It needs `app/android/key.properties` with the key that every
version is signed with. **Keep a copy of the key and its password somewhere
safe.** Without it no phone can update again. It is never in git.
