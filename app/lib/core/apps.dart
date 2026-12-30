/// The apps whose notifications are read.
library;

import '../data/radar_store.dart';

const whatsApp = 'com.whatsapp';
const _whatsAppBusiness = 'com.whatsapp.w4b';

/// Both have the same groups for this app, and one switch.
const whatsApps = {whatsApp, _whatsAppBusiness};

/// Which most students need, in the order they are offered.
const suggestedApps = [
  whatsApp,
  _whatsAppBusiness,
  'com.instagram.android',
  'com.google.android.gm',
  'com.microsoft.office.outlook',
  'com.yahoo.mobile.client.android.mail',
  'com.samsung.android.email.provider',
];

const mailAppIds = {
  'com.google.android.gm',
  'com.microsoft.office.outlook',
  'com.yahoo.mobile.client.android.mail',
  'com.samsung.android.email.provider',
};

/// Of these only the chats the student chooses are read, never the rest.
const chatApps = {
  'com.instagram.android',
  'org.telegram.messenger',
  'org.telegram.messenger.web',
  'com.facebook.orca',
  'org.thoughtcrime.securesms',
  'com.snapchat.android',
  'com.discord',
};

bool isWhatsApp(String app) => whatsApps.contains(app);

/// What is read of an app that is on.
String howRead(String app) => isWhatsApp(app)
    ? 'The groups you choose'
    : chatApps.contains(app)
    ? 'The chats you choose'
    : mailAppIds.contains(app)
    ? 'Important mails'
    : 'What looks important';

const _prefix = 'chat:';

/// Whether it is a chat of another app than WhatsApp.
bool isAppChat(String groupId) => groupId.startsWith(_prefix);

/// The app and the name in the id of such a chat.
({String app, String name}) appChat(String groupId) {
  final parts = groupId.split(':');
  return (app: parts[1], name: parts.skip(2).join(':'));
}

/// The app that [group] is read from.
String appOf(Group group) =>
    isAppChat(group.id) ? appChat(group.id).app : whatsApp;
