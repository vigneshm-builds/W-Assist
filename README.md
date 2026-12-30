# Deadline Radar

An Android app that finds the deadlines in WhatsApp class groups and mails,
keeps them in one list and reminds you before they are due. It understands
English and Tanglish.

- Reads new messages by itself from the groups you choose, and important mails.
- Moves a date when the group moves it, shows who said so, and can undo it.
- Reads the text in photos of notices.
- Learns what matters to you from your own choices.
- Free, without an account. Chats and mails never leave the phone.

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
flutter build apk --release --target-platform android-arm64
```
