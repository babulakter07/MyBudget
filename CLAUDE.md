# MyBudget — project guide for Claude

Offline-first personal/family finance app. Flutter (Android-first), Dart, Drift/SQLite, Riverpod 3, GoRouter, Material 3.
No backend, no Firebase, no REST, no cloud. All data local. Full requirements: `docs/SPEC.md`.

## Toolchain (this machine)
- Flutter 3.50 at `C:\flutter\bin`, Android SDK `C:\Android\Sdk`, JDK 17 (Temurin). If `flutter` is not on PATH in a shell: `export PATH=/c/flutter/bin:$PATH` (bash) / `$env:Path="C:\flutter\bin;$env:Path"` (PowerShell).
- After editing Drift tables or anything with `part '*.g.dart'`: `dart run build_runner build --delete-conflicting-outputs` (slow, ~2 min; run it in ONE place only, never from parallel agents).
- Verification after every change: `flutter pub get`, `dart format .`, `flutter analyze`, `flutter test`. Never claim done unless these pass.
- If `flutter test` fails with "failed to delete build\native_assets\windows\sqlite3.dll", a stale `flutter_tester` process holds the lock. Ask the user before killing it; don't kill a tester another agent may be using.
- Parallel agents must run heavy commands through `tool/locked.sh <cmd>` (mkdir-based lock) so test/analyze runs don't collide.
- **UI imports: `package:material_ui/material_ui.dart` ONLY.** `package:flutter/material.dart` is a separate Material copy; dialogs/bottom sheets from it crash under the app's `material_ui` MaterialApp (this was the dead "Add category" button). Widget tests must use `material_ui` too.
- Windows release builds need `kotlin.incremental=false` in `android/gradle.properties` (project on D:, pub cache on C:). If the final APK copy fails with "file in use", run `android/gradlew --stop` and rebuild. See `/mybudget-release`.

- Play application ID is `com.babulakter.mybudget` (Kotlin package/namespace stays `com.mybudget.my_budget`).
- Store assets: `docs/STORE_LISTING.md`, `docs/store/`, manual in `docs/manual/` (rebuild with `flutter test tool/make_manual.dart`). Fictional screenshot data: `flutter test tool/make_sample_data.dart`; never use a user backup for public pictures.

## Architecture (feature-first clean architecture)
```
lib/
  main.dart                      # bootstraps prefs + DB, ProviderScope overrides
  app/        (app.dart, router/app_router.dart, theme/, shell/, app_constants.dart)
  core/       (database/, errors/, utils/money.dart, widgets/)
  shared/providers/core_providers.dart   # appDatabaseProvider, sharedPreferencesProvider, activeProfileIdProvider
  features/<feature>/
      domain/        entities / view models / filters (no Flutter, no Drift imports in business rules)
      data/          repository over Drift (all SQL lives here)
      providers/ or data/*_providers.dart   Riverpod providers
      presentation/  screens + widgets (no SQL, no business logic)
test/<feature>_*_test.dart
```
Implemented (all sprints, schema v2): profiles, categories, sub_categories, cost_items, accounts, budgets (monthly + category, RESET rollover), transactions (expense/income/transfer, edit, soft delete + undo, audit log, idempotency keys), ledger (account + budget, SQL window functions), dashboard, reports (monthly/yearly/custom range, PDF + CSV), backup (manual JSON export, validated atomic restore with safety backup, WorkManager auto backup), About screen. Shell: `app/shell/home_shell.dart` tabs = `DashboardView`, `BudgetView`, `AddTransactionView`, `LedgerView`, `ReportsView`; routes in `app/router/app_router.dart`.
**Sprint 9 (schema v4):** recurring transactions (`features/recurring`, idempotency key `rec:<ruleId>:<date>`, catch-up on start/resume), local notifications + budget alerts (`features/notifications`), savings goals (progress = linked account balance), debts/loans (separate ledger, never touches accounts/budgets), tags + receipt attachments (`features/tags`, `features/attachments`, files under `core/storage/app_paths.dart`), search (`features/search`), insights/forecast (`features/insights`), per-category budget carry-over (`category_budgets.rollover_enabled`), app lock + theme (`features/security`, `features/preferences`), backup format v2 (v4 tables, embedded photos, optional AES-256-GCM password envelope `MYBUDGET-ENC`), CSV import (`features/import`, idempotency key `import:<sha>:<n>`), quick-add (repeat last, favourite cost items, calculator keypad), offline error log (`core/logging/app_logger.dart`, shared from Settings).
Background chores (post due recurring txns, resync reminders, budget alerts after data changes) run from `app/startup/app_tasks.dart` (`AppTasks`, wrapped inside `AppLockGate` in `app.dart`). Android: `MainActivity` is a `FlutterFragmentActivity` with `FLAG_SECURE`.
Not yet done: real-device testing (biometrics, notifications, camera and photo picker, launcher shortcuts are untested on hardware), release keystore, custom launcher icon, Play Store listing, app bundle, home-screen widget (native Kotlin), foreign-currency ACCOUNTS, translated repository error messages, Bangla copy review.

**Sprints 10-11 (schema v5 + localization):**
- Multi-currency: profile currency = base. A transaction may be ENTERED in a foreign currency with a manual rate (`exchange_rates`); `amount_minor` is always the converted base amount, `original_amount_minor/original_currency/rate_micro` keep what was typed (all-or-none, expense/income only; invariant `amount_minor == convertToBaseMinor(...)` enforced in the repository and backup validator). Accounts, budgets, reports stay in base. Helpers: `core/utils/currency.dart`. Ledger/search/report rows still show only the base amount.
- Receipt files of transactions soft-deleted > 30 days ago are purged at start/resume (`AttachmentRepository.purgeDeletedTransactionAttachments`). Launcher shortcuts (quick_actions) open the Add tab via `homeTabProvider`.
- Localization (English + Bangla): `context.l10n.<key>` (`lib/l10n/l10n.dart`, falls back to English when a test has no delegate). NEVER edit `lib/l10n/*.arb` or `lib/l10n/generated/**` by hand: write `l10n_parts/<module>_{en,bn}.arb` (keys must start with the camelCase module name; reuse `common*` keys), then run `PYTHONUTF8=1 tool/l10n.sh` (merge + parity/placeholder checks + `flutter gen-l10n`). Keys with placeholders need `@key` metadata in the English part. `python tool/find_hardcoded.py [paths]` lists unlocalized UI literals; `test/l10n_parity_test.dart` guards en/bn parity. Bangla widget tests use `test/l10n_test_helpers.dart` (`localizedApp`). The app's delegates MUST include `GlobalCupertinoLocalizations.delegate` from `cupertino_ui` (MaterialApp's default Cupertino delegate is English-only and triggers a "locale bn not supported" error).
- Why the ARB rule matters: `lib/l10n/app_*.arb` is regenerated from `l10n_parts/` on every `tool/l10n.sh` run, so keys or edits made only in the merged files are silently lost (and the build breaks on missing getters). This has happened three times; after any l10n change, confirm every new key lives in a part file.
- Deliberately NOT localized: repository/service `AppException` messages, PDF/CSV content (the `pdf` package cannot shape Bengali conjuncts), log text, notification channel names, brand text. Digits stay ASCII (`formatMinor`). Bangla wording has not had a native-speaker review.

**Sprint 12 (schema v6, backup format v4):** bank loans, credit cards, wallets.
- `features/loans` (tables `loans`, `loan_payments`): amortization derived at query time (reducing/flat, weekly/monthly/yearly, no date drift); payments are a waterfall over installments; principal/tenure/frequency/method/dates lock after the first live payment, but interest rate and installment stay editable (variable-rate revisions re-derive the whole schedule); no late fees on loans. Calculator in `domain/loan_calculator.dart`.
- `features/credit_cards` (tables `credit_cards`, `credit_card_bills`, `credit_card_payments`): a bill = NEW charges of a statement month; payments belong to one bill; min payment = max(floor, % of bill); late fee = max(floor, % of unpaid minimum) after due date if minimum unpaid; simple daily interest APR/365 on unpaid principal (from due date, or from statement date when `interest_from_statement`); policy documented in `domain/credit_card_calculator.dart`. No VAT, no unbilled spend. Unique active bill per card+month (partial index).
- `features/wallets` (no tables): overview of accounts by type + per-account detail with Add money / Transfer-Withdraw (via TransactionRepository) and ledger with "balance after" (LedgerRepository). Credit-card accounts excluded from the total.
- Loans and cards are separate ledgers like debts (no account/budget effect). Routes `/wallets`, `/loans`, `/cards` (+ `/:id`, `/cards/:id/bills/:billId`), Settings > Plan tiles, manual topics `wallets`/`loans`/`cards` (en+bn), `maxSupportedSchemaVersion` = 6.

**Sprint 13 (schema v7, backup format v5):** fixed deposits (FDR / DPS / Sanchaypatra) and loan closing. Business rules are copied from the MegaFeed project (`D:\MyProject\MegaFeed`, `DepositSchemeService.cs`, `LoanService.cs`), not from generic bank maths: check it before inventing rules.
- `features/fixed_deposits` (tables `fixed_deposits`, `fixed_deposit_terms`, in `database_tables_v7.dart`): a deposit is a chain of INSTRUMENTS (terms). Each has its own instrument number (unique per profile, case-insensitive), issue date, tenure in DAYS (30 days = 1 month; maturity = issue date + days), rate (bp), principal. Interest, tax and bank charge are typed in when the instrument is closed (the app only suggests interest = principal x rate x days / 365); net received = principal + interest - tax - charge, with an optional final-net override. Outcome is `encashed` or `reissued`; a reissue opens a NEW linked instrument (`renewed_from_term_id`, new number/date/tenure/rate) whose principal = the old net received. Closed instruments cannot be edited; an archived deposit cannot be closed. Separate ledger like loans/debts (no account/budget effect). Routes `/fd`, `/fd/:id`; More menu entry; maturity reminders (7 days before, 1 day before, on the day) via `features/notifications` source `fdr`.
- Loans (v7 columns on `loans`): `closing_type` (`early` | `adjusted`), `closed_date`, `closing_remarks`, `closing_paid_minor`, `parent_loan_id`. `LoanRepository.closeEarly()` records the amount paid as a payment and closes the loan; `adjust()` closes the old loan as `adjusted` and creates a NEW loan linked through `parent_loan_id` (principal usually = old remaining principal + new money). A closed loan cannot be edited, paid or have payments voided. Remaining principal/interest/installments are exposed on `LoanPosition` for the early-closure sheet.
- Not ported from MegaFeed on purpose: fiscal years, branch scoping, instrument documents, per-reminder on/off and configurable reminder days, DPS installment schedules (scheme type is only a label).

**Backup folder:** `FolderBackupService` (`features/backup/data`) writes encrypted copies to a user-chosen SAF folder from the foreground (`AppTasks`: start, resume, pause), only when the exported tables changed. Native side: `BackupFolderChannel.kt` (folder access + Keystore-wrapped password); it exists only in `MainActivity`, so the WorkManager isolate cannot use it. Settings live in SharedPreferences, never in a backup. Pruning deletes only this install's files (id in the name): keep that rule, or a reinstall could erase older copies. The home backup reminder counts manual and folder copies, not automatic ones.

**Upcoming payments:** `features/upcoming` is read only. It takes amounts from the loan, card and debt repositories (don't re-derive them) and lists only money the user owes (expense recurring rules, `borrowed` debts). Entries are grouped per item and overdue/coming. A loan that is also set up as a recurring expense appears twice.

**DPS (schema v8, backup format v6):** `features/dps` (tables `dps_accounts`, `dps_payments`, in `database_tables_v8.dart`). MegaFeed has no DPS, so the rules come from Bangladeshi bank terms, which differ: late fee, grace days, missed-installment limit, tax rate and the bank's quoted maturity are therefore per account. Deposits are whole installments, settled oldest first; the schedule is derived. Installment, term and dates lock after the first live deposit. The estimate is a monthly-compounded annuity-due and is only a guide; excise duty is never calculated, and closing figures are typed from the bank statement. The app warns about closure risk but never closes an account. Separate ledger like loans. FD records labelled 'DPS' are left as they are.

**Budget month (schema v10, backup format v8):** months are calendar months, but every expense and income has `financial_transactions.budget_month` ('yyyy-MM', null = month of the date; always null for transfers). Budgets, carry-over, alerts, dashboard, budget ledger, insights and monthly/yearly reports group by it: use `BudgetMonth.sql` / `budgetMonthKey` from `core/utils/budget_month.dart`, never a `txn_date` range, for those. Account balances, account movements, account ledger, wallets, search, tag and custom range reports use `txn_date`. `financial_profiles.current_budget_month` is the user's default: it only moves entries of the month just before it forward (`BudgetMonth.resolve`). CSV import uses each row's date month. Schema v9 was an unreleased test build (its `month_start_day` column is ignored).

**Earnings and deductions (schema v12, backup format v10):** `features/tracker` (tables `pay_sheets`, `pay_heads`, `pay_entries`, in `database_tables_v12.dart`). Fully independent: it never touches accounts, budgets or transactions. Every entry is in a sheet (a source or a salary; one or many): the combined view only sums, `mergeSheets` moves entries and deactivates the source sheet. Sheets and heads are switched active/inactive, never deleted. UI labels the two kinds "Add" and "Deduction". Heads are user-configured, each either an earning or a deduction (fixed once created; unique per kind). An entry has amount, date, optional party (employer / source / paid to) and note; remove = soft delete with undo. Periods are calendar month / year / all by entry date (not `budget_month`). It replaced the v11 salary tracker: the `flow_*` tables stay only for old data and backups, and `AppDatabase.copyLegacyTracker()` copies them into the new tables on upgrade and when restoring a backup older than format 10.

### Data conventions (schema v4)
- Transaction/opening dates are text `'yyyy-MM-dd'` (`core/utils/date_keys.dart`), not DateTime, so they sort and group without timezone drift.
- `financial_transactions`: one row per transfer (`account_id` source, `to_account_id` destination); name snapshots; `idempotency_key` unique per profile; `is_deleted` rows are excluded from every ledger/report/balance/budget calculation.
- Account balance = opening + income - expense + transfers in - transfers out (non-deleted, dated on/after opening date). Budget remaining = budget - expense; never confuse it with cash balance.
- Dashboard/report decisions: avg daily expense divides by days elapsed for the current month; avg monthly = yearly/12; lowest month = min among months WITH expense ('-' if none); ties go to the earliest month.
- PDFs print money as `BDT 12,000.50` (default PDF fonts lack the taka sign and Bengali glyphs).
- Debts are a separate ledger: outstanding = principal - non-deleted payments; no account/budget effect. Goal progress = linked account balance, one active goal per account.
- Category budget with `rollover_enabled`: effective allowance = amount + max(0, previous month's effective allowance - spend), chain breaks when a month has no row or the flag is off; the monthly total never carries. Copying a month keeps the flag.
- Backup files: format v2 (v1 still restores); encrypted files are detected by the `MYBUDGET-ENC` magic, not by file name. Auto/safety backups are plain and exclude photos.
- Backup retention: only `auto` backups are pruned (newest N, 3..30, default 7); `manual` is never auto-pruned; `safety` keeps the newest 5.

## Non-negotiable rules
1. **Money = integer minor units** (paisa). Never double. Use `core/utils/money.dart` (`parseMajorToMinor`, `formatMinor`). Default currency BDT (৳).
2. **Profile isolation:** every profile-owned table has `profile_id`; child tables use composite FKs `(profile_id, parent_id)`; EVERY repository query filters by `profile_id`; cross-profile ids are rejected (`ProfileMismatchException`/`NotFoundException`) before touching the DB. Profile-scoped providers must `ref.watch(activeProfileIdProvider)`.
3. **No hard deletes** for master or financial data — use `is_active` / soft delete + audit log. Keep name snapshots on transactions.
4. Names unique case-insensitively within their parent (unique indexes with `COLLATE NOCASE`, created in `AppDatabase._createIndexes`); repositories also pre-check and map DB violations to `DuplicateNameException`.
5. Financial writes use Drift `transaction(...)`. Running balances are computed (window functions/queries), never stored.
6. Schema changes: bump `AppDatabase.currentSchemaVersion`, add a stepwise `onUpgrade` migration (never rewrite earlier steps), add a migration test, regenerate code.
7. No mock/seed data in production code. Errors are `AppException` subclasses (`core/errors/app_exception.dart`) with user-readable messages.
8. Riverpod 3: use `Notifier`/`AsyncNotifier`/`StreamProvider`; no `StateNotifier`/`StateProvider`.
9. Do not redesign finished modules without a real architectural reason; extend, don't restructure.

## Testing conventions
- Repository tests use real `AppDatabase.memory()` (no mocks); insert parents directly via `db.into(...)`.
- Widget tests with Drift streams: teardown must be `await tester.pumpWidget(const SizedBox()); await tester.pump(const Duration(seconds: 1)); await tester.runAsync(() => db.close());` or the test hangs (10-minute timeout). Avoid `pumpAndSettle` with live streams; use bounded `pump(Duration)` (and `runAsync(Future.delayed)` so Drift streams can emit).
- Route transitions need `pump(100ms)` then `pump(600ms)`; call `tester.ensureVisible` before tapping list items near the bottom of the 800x600 test viewport.
- Migration tests build a hand-written old-schema DB via `NativeDatabase.memory(setup: ...)` with `PRAGMA user_version`, then open `AppDatabase` (see `test/migration_v2_test.dart`).
- `test/app_smoke_test.dart` boots the real `MyBudgetApp` (router + shell); keep it passing after any wiring change.
- Each feature: create, duplicate, cross-profile rejection, FK enforcement, edit, deactivate-preserved, search/filter.

## Working process (how Sprints 1–8 were built — repeat for new work)
1. Inspect workspace/toolchain; read `docs/SPEC.md` for the sprint.
2. Lead writes the shared contract FIRST: Drift tables + migration, `build_runner`, shared providers, error types.
3. Fan out parallel agents, **one per feature module**, each owning only its own folders (`lib/features/<x>/**`, its tests). Tell them: don't edit `.g.dart` or run build_runner, don't touch other modules, depend on other features only via DB tables/shared providers. The lead (or one agent) owns router/app shell.
4. Lead integrates: format, analyze, full test, fix cross-module issues, then report.
5. Sprint report: files created/modified, DB changes, features done, tests run + results, known limitations, remaining tasks. Do not start the next sprint until acceptance criteria pass.
6. Use the `/mybudget-feature` skill for this workflow and `/mybudget-release` to build, sign and publish. Agent brief template: `docs/AGENT_BRIEF.md`.

## Git
Remote: https://github.com/babulakter07/MyBudget.git (branch `main`). Commit/push only when the user asks.
