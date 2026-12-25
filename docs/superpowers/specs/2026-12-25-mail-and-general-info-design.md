# Mail and general information: design

Adds to `2026-12-24-deadline-radar-design.md`. What is not named here stays as it is.

Status: approved and built (2026-12-25)

## 1. What this is and why

Important mails get lost among promotions, over several accounts. The app should catch them and remind, as it does for the class group. It should also catch things that are not about a subject: fees, forms, interviews, bills, holidays, a changed room.

Goals:

- Read new mails of several accounts from their notifications.
- Leave promotions out, without hiding a mail that might matter.
- List anything important, from mail or a chosen WhatsApp group, with or without a date.

Not in this version: older mails, full mails, attachments, sending or changing mail, signing in, joining the same event from mail and WhatsApp into one.

It has failed if an important mail is dropped without a trace, if promotions fill the list, or if the app needs the internet.

## 2. Approaches

| Way | For | Against |
|---|---|---|
| **Notifications (chosen)** | No password, no internet, free, same way as WhatsApp | Sees only what the notification holds; nothing if there is none |
| Signing in to each mailbox | Full and older mails | Internet access, sign-ins, Google's approval for sharing the app |
| Sharing single mails by hand | Simple | Does not stop mails being missed |

## 3. What you see

- **Home:** one list by date, as now. Each item says where it is from: the group, or the mail account.
- **Important:** below the dates, things without a date, such as "Class in room 204" or "Results are out". They leave when ticked, or after 14 days.
- **Not sure:** one line on home with a count, such as "3 mails to check". Each has *Important*, *Not important*, *Always from this sender* and *Never from this sender*. No notification for these. They are deleted after 14 days.
- **Settings > Mail:** which mail apps to read, the accounts seen so far with a switch for each, and the senders you decided on.
- **Mail check**, on the same page: when the last mail of each account came, and what was done with it (listed, important, not sure, left out). This is how a mistake is found without test mails.

A new important item gives one notification at once. Reminders are the same as for deadlines.

## 4. Reading mail

- The listener that reads WhatsApp also takes notifications of the mail apps you switch on: Gmail, Outlook, Yahoo Mail and Samsung Email at first. All are off until you choose.
- From each it takes the sender, the subject, the preview text, the account and the time.
- Layouts differ between apps and versions. The reader tries the long text, then the short text, then the lines of a grouped notification. "5 new messages" alone is not a mail and is skipped.
- When the account cannot be told, the mail is filed under the name of the mail app.
- The same mail shown twice counts once.
- The layouts are not yet checked on the real phone. They are tested with made-up notifications first, and with your real mails at the end.

## 5. Sorting a mail

In this order; the first that fits decides:

1. **Your choice for the sender:** always or never.
2. **Codes and sign-in alerts** (one-time passwords, "new sign-in"): dropped at once, never stored.
3. **Important:** it asks for something or tells of an event that concerns you (pay, register, submit, attend, interview, exam, fee, bill, appointment, result, cancelled), and has no strong sign of advertising.
4. **Promotion:** signs of advertising (% off, sale, offer, coupon, shop now, newsletter, unsubscribe) and nothing from step 3. Left out.
5. **Both, or neither:** Not sure.

"Last date to register, 50% off" is both, so it goes to *Not sure*, not into the list. A mail is never judged by one word alone.

All of this is rules on the phone. No AI service and no cost.

## 6. General information

- New kinds beside assignment, quiz, exam and the others: **payment, form or registration, interview, event, appointment, travel, notice**.
- The title says what it is: "Exam fee", not "Exam"; "Exam registration"; "Interview".
- An event needs a word for it and a date. "See you on Friday" stays out.
- Without a date, a message is *Important* only with a clear announcement: changed room or time, holiday, results, hall ticket. In a chat this is stricter than in mail, because people talk more there.
- Subjects keep working as they do now, and are not needed for any of this.

## 7. Which message replaces which

- A mail can change only something that came from **the same sender in the same account**. "The interview is postponed" from one company never moves another's.
- Mail and WhatsApp never change each other. The same exam from both shows twice; one can be dismissed.
- Undo and history work as for the group.

## 8. Privacy

- Still no internet permission; the build check stays.
- Mail apps are off until you switch them on. Notifications of any other app are ignored.
- Codes and promotions are not stored. For the rest, only the sender, subject and preview are kept, on the phone.
- "Delete all data" removes mail, senders and choices too.

## 9. Known limits

- No notification, no mail. Mail apps may not notify about every mail, and accounts with notifications off are not read.
- A date further down a long mail can be cut off. Such a mail is still listed as Important or Not sure, with a note to open it.
- Mails that came before switching on are read only while their notification is still showing.
- Rules make mistakes. Keep checking the inbox for what is critical.

## 10. Testing

- The rules: at least 60 made-up mails (college, bank, travel, jobs, shops, newsletters), including unclear ones. No important one may be left out; those the rules cannot settle must land in Not sure.
- The reader: one made-up notification for each layout, checked without a phone.
- All tests of today must still pass, so class deadlines do not get worse.
- At the end on the phone: with your real mails, by the Mail check page, which you read yourself.

## 11. Build order

1. General information in the reader (useful for WhatsApp alone).
2. Sorting of mails.
3. Reading mail notifications, accounts and storage.
4. Screens: Important, Not sure, Mail settings, Mail check.
5. All tests, one review, fixes, install.
