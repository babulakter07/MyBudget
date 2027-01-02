# Publishing MyBudget on Google Play

Checked against Google's help pages on 31 December 2026. Google changes these rules often, so trust the
Play Console screen over this file if they differ.

## Overview

| Step | What | Waiting time |
|---|---|---|
| 1 | Create a Google Account | Minutes |
| 2 | Create a Play Console developer account (US$25, once) | Identity check: not fixed, allow several days |
| 3 | Create your signing key and build the app bundle | Under an hour |
| 4 | Create the app and fill in the store listing and forms | A few hours |
| 5 | Closed test: 12 testers for 14 days (new personal accounts) | **At least 14 days** |
| 6 | Apply for production access | Usually 7 days or less |
| 7 | Release | Review time varies |

Plan for **four weeks or more** from start to public release.

---

## 1. Create a Google Account

Use a separate account for publishing, not your everyday one. You must be **18 or older**.

1. Open <https://accounts.google.com/signup>.
2. Choose **Create account > For my personal use**.
3. Enter your name, **exactly as on your National ID or passport**.
4. Enter birthday and gender.
5. Choose a Gmail address (for example `yourname.apps@gmail.com`) and a strong password.
6. Add a recovery phone number and recovery email.
7. Turn on **2-Step Verification** (Google Account > Security). If this account is lost, so is your app.

## 2. Create the Play Console developer account

### Have these ready
- National ID card or passport.
- Proof of address (for example a utility bill or bank statement in your name).
- A **Visa or Mastercard that works for international payments**, in your own legal name. Prepaid cards are
  not accepted. In Bangladesh this usually means a dual-currency card with international (USD) use enabled;
  ask your bank.
- An Android phone, for device verification.

### Personal or organization?
| | Personal | Organization |
|---|---|---|
| For | You as an individual | A registered company |
| Extra documents | None beyond ID and address | Company registration and a D-U-N-S number |
| 12-tester rule | Yes | No |

Choose **Personal** unless you have a registered company.

### Steps
1. Sign in with the new Google Account and open <https://play.google.com/console/signup>.
2. Choose the account type.
3. Enter the developer name (shown under your app), and your contact and developer email.
4. Accept the Developer Distribution Agreement.
5. Pay the **US$25** fee. It is **not refunded** if your identity details are rejected, so type them exactly
   as on your documents.
6. Complete identity verification: upload ID and address proof.
7. Install the **Play Console** app on your Android phone and verify the device.

### What the public will see
For a personal account, your **developer email is shown on Google Play**, and Google's verification page
indicates your **legal name and address** can be published too. Your contact email and contact phone are not
shown. Read the current wording during signup and use an email you are happy to make public.

---

## 3. Prepare the app

### 3.1 Decide the package name now
The app ID is `com.babulakter.mybudget`. **It can never be changed after the first upload.** If you want a
different one (for example one based on your own domain), change it before step 4.

### 3.2 Create your signing key (once)
Run this yourself in PowerShell. It asks for a password and your details.

```powershell
& "$env:JAVA_HOME\bin\keytool.exe" -genkey -v -keystore D:\Keys\mybudget-upload.jks `
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

(If `JAVA_HOME` is not set, use the full path to `keytool.exe` in your JDK 17 `bin` folder. Create `D:\Keys`
first.)

Then create `android\key.properties`:

```properties
storePassword=YOUR_PASSWORD
keyPassword=YOUR_PASSWORD
keyAlias=upload
storeFile=D:/Keys/mybudget-upload.jks
```

- **Back up the `.jks` file and the password** in two safe places.
- **Never commit or share them.** `key.properties` and `*.jks` are already ignored by git.
- Accept **Play App Signing** when Play Console offers it. Google then holds the app signing key, and a lost
  upload key can be reset.

### 3.3 Build the app bundle
Free several GB on drive C: first. Then:

```powershell
cd D:\MyProject\MyBudget
flutter pub get
flutter analyze
flutter test
flutter build appbundle --release
```

Upload this file: `build\app\outputs\bundle\release\app-release.aab`. The build stops if `key.properties`
is missing.

For every later upload, raise the number after `+` in `pubspec.yaml` (now `1.3.0+4`) and update
`lib/app/app_constants.dart` to match.

**Note:** your phone's test APK is signed with the debug key, so the Play version cannot install over it.
Export a backup, uninstall the test app, install from Play, then restore.

### 3.4 Test on a real phone
Not yet tested on hardware: fingerprint lock, notifications, camera and photo picker, home screen shortcuts,
backup folder. Also check backup and restore, PDF/CSV export and Earnings & deductions.

---

## 4. Create the app in Play Console

**All apps > Create app**: name, default language, **App**, **Free**, accept the declarations.
A free app cannot later be made paid.

### 4.1 Store listing graphics
| Item | Requirement |
|---|---|
| Icon | 512 x 512, 32-bit PNG, up to 1 MB |
| Feature graphic | 1024 x 500, JPEG or 24-bit PNG (no transparency) |
| Phone screenshots | 2 to 8, PNG or JPEG, sides 320 to 3840 px, long side at most 2.3 x short side |

Ready to upload: `docs/playstore_icon_512.png` and `docs/playstore_feature_graphic.png` (draft; change
the wording in `tool/make_feature_graphic.py` and run it again).

Suggested screenshots: Home, Add transaction, Budget, Earnings & deductions, Reports, Bangla view.
Use made-up data, never your real finances. The app blocks screenshots on the phone (`FLAG_SECURE`), so
capture them from a test build with that flag turned off, and turn it back on before the release build.

### 4.2 Store listing text (draft)
**App name:** MyBudget: Expense & Budget

**Short description** (80 characters max):

> Offline budget and expense tracker for your family. No sign-up, no ads.

**Full description:**

> MyBudget keeps track of your family's money on your own phone. No account, no internet, no ads.
>
> - Record income, expenses and transfers
> - Monthly and category budgets with alerts
> - Earnings & deductions: see what you earned, what was spent and what is left
> - Cash, bank and mobile wallet balances
> - Loans, credit cards, fixed deposits, DPS and debts
> - Recurring entries and reminders
> - Reports with PDF and CSV export
> - Backup and restore, with optional password protection
> - App lock, light and dark themes
> - English and Bangla

Do not add words like "Best" or "Top", emojis, or "Install now".

### 4.3 Privacy policy
A public web page is required. The text is in `docs/PRIVACY_POLICY.md`. Publish it on a page anyone can open
without signing in, such as GitHub Pages or Google Sites, and paste the link into Play Console. The policy
says the support email is on the store listing, so make sure it is.

### 4.4 App content forms
Answers based on the current app. Review them yourself, since you are responsible for them.

| Form | Answer |
|---|---|
| Privacy policy | The link from 4.3 |
| App access | All features available without sign-in |
| Ads | No ads |
| Content rating | Complete the questionnaire; no violence, gambling or user content |
| Target audience | 18 and over |
| Data safety | No data collected, no data shared |
| Government app | No |
| Health | No health features |
| Financial features | Required for every app. MyBudget only records what you type: it offers no loans, payments, banking or investing. Pick the option that matches after reading the list |
| Category | Finance |

The app requests: biometric, notifications, run at startup, vibrate, wake lock, foreground service and
network state (the last few come from the background task library). It does not request the internet
permission.

---

## 5. Closed test (new personal accounts)

1. **Testing > Closed testing > Create track**, upload the `.aab`, add release notes.
2. Add testers by email list (Gmail addresses) or a Google Group.
3. Send them the opt-in link. Each must **opt in** and install from Play.
4. You need **at least 12 testers opted in for 14 days in a row**. Invite 15 to 20, since anyone who leaves
   resets their own 14 days.
5. Ask them to use the app and send feedback, and keep notes of what you fixed. You are asked about the test
   when applying.

## 6. Apply for production

On the Play Console **Dashboard**, choose **Apply for production** and answer the questions about your test.
Google's review usually takes seven days or less.

## 7. Release

**Production > Create new release** > upload the bundle > release notes > choose countries > **Send for
review**. For updates, consider a staged rollout (for example 20% first).

---

## Checklist
- [ ] Google Account with 2-Step Verification
- [ ] Developer account paid and identity verified
- [ ] Package name final
- [ ] Signing key created and backed up
- [ ] App tested on a real phone
- [ ] Privacy policy online
- [ ] Icon, feature graphic and screenshots ready
- [ ] Store listing and app content forms complete
- [ ] 12 testers for 14 days
- [ ] Production access granted
- [ ] Released

## Official links
- [Get started with Play Console](https://support.google.com/googleplay/android-developer/answer/6112435)
- [Verify your developer identity](https://support.google.com/googleplay/android-developer/answer/10841920)
- [Testing requirements for new personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465)
- [Store listing graphics](https://support.google.com/googleplay/android-developer/answer/9866151)
- [Target API level](https://support.google.com/googleplay/android-developer/answer/11926878) (the app targets 36, which meets the current rule)
- [Financial features declaration](https://support.google.com/googleplay/android-developer/answer/13849271)
- [Create a Google Account](https://support.google.com/accounts/answer/27441)
