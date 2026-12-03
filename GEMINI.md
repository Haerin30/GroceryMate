# GEMINI.md — GroceryMate Technical Specification

## 1. Tech Stack & Runtime

### Core Technologies
- **Language:** Dart
- **Framework:** Flutter (Material 3)
- **Database & ORM:** SQLite via Drift
- **Architecture:** Feature-first architecture with Repository Pattern
- **State Management:** `ChangeNotifier`
- **Application Model:** Offline-first (SQLite is the primary source of truth; no cloud backend)
- **Target Platform:** Android-first

### Key Packages & Tools
- `drift` & `drift_flutter` — SQLite database integration
- `drift_dev` & `build_runner` — Drift code generation
- `mobile_scanner` — Barcode scanning
- `flutter_test` — Automated unit, widget, repository, and migration tests

Use existing dependencies and utilities whenever possible. Do not introduce new packages without a clear requirement.

### Important Application Identifiers
Do not change these unless explicitly requested:

| Identifier | Value |
| :--- | :--- |
| App name | `GroceryMate` |
| Dart package | `grocery_scan` |
| Android application ID | `com.groceryscan.grocery_scan` |
| Dart import prefix | `package:grocery_scan/...` |
| Main application class | `GroceryScanApp` |
| iOS bundle identifier | `$(PRODUCT_BUNDLE_IDENTIFIER)` |

### Data & Currency Rules
- **Currency:** Philippine Peso (`PHP`).
- Store monetary values as **integer centavos** (`int`). Never use floating-point (`double`) arithmetic for money calculations.
- Store quantities using **thousandths** (`int`) where applicable.
- Reuse existing quantity conversion, estimated-cost, and money formatting utilities.
- Use **UUIDs** for database primary keys/identifiers.
- Preserve historical product details through **snapshots**.

---

## 2. Folder Structure

- `lib/` — Application source code.
- `lib/core/` — Shared infrastructure, utilities, theme, and common widgets.
- `lib/core/database/` — Drift database definition, tables, migrations, and generated `.g.dart` database code.
- `lib/features/` — Feature-first modules (Grocery Lists, Product Catalog, Shopping History, Budget, Statistics, Settings).
- `test/` — Automated unit, widget, repository, and database migration tests.

### Architectural Responsibilities
- **Screens & Widgets:** UI presentation and user interaction only; keep business logic out of widgets.
- **Controllers:** `ChangeNotifier`-based state management and coordination.
- **Repositories:** Data access contracts and SQLite/Drift operations.
- **Database Layer:** Drift tables, queries, constraints, transactions, and migrations.
- **Models:** Domain data representations.

Inspect existing directories before creating or moving files. Do not introduce a remote API layer or cloud services.

---

## 3. Exact CLI Commands (Windows PowerShell)

- **Project Directory:** `C:\Users\Cris M. Toring\Documents\grocery_mate_git_recovery`

The `flutter.bat` wrapper has previously encountered `Access Denied` and engine-version detection errors on this machine. Prefer invoking the Dart SDK executable directly:

```powershell
$Dart = "C:\flutter\bin\cache\dart-sdk\bin\dart.exe"
$FlutterSnapshot = "C:\flutter\bin\cache\flutter_tools.snapshot"
$FlutterPkgConfig = "C:\flutter\packages\flutter_tools\.dart_tool\package_config.json"
```

- **Install / Resolve Dependencies:**
  ```powershell
  & $Dart --packages="$FlutterPkgConfig" "$FlutterSnapshot" pub get
  ```
- **Format Dart Files:**
  ```powershell
  & $Dart format lib test
  ```
- **Run Static Analysis:**
  ```powershell
  & $Dart --packages="$FlutterPkgConfig" "$FlutterSnapshot" analyze
  ```
- **Run All Automated Tests:**
  ```powershell
  & $Dart --packages="$FlutterPkgConfig" "$FlutterSnapshot" test
  ```
- **Run Focused Test File:**
  ```powershell
  & $Dart --packages="$FlutterPkgConfig" "$FlutterSnapshot" test test/path/to/test_file.dart
  ```
- **Run Tests with Coverage:**
  ```powershell
  & $Dart --packages="$FlutterPkgConfig" "$FlutterSnapshot" test --coverage
  ```
- **Generate Drift Code (after schema or annotation changes):**
  ```powershell
  & $Dart run build_runner build
  ```
- **Run App (Android device/emulator):**
  ```powershell
  & $Dart --packages="$FlutterPkgConfig" "$FlutterSnapshot" run
  ```
- **Check Git Diff:**
  ```powershell
  git diff --check
  git status
  ```

---

## 4. Coding Standards & Domain Rules

### Naming & Style
- Classes and enums: `UpperCamelCase`
- Methods, variables, and fields: `lowerCamelCase`
- Files and directories: `snake_case`
- Constants: Follow existing project conventions.
- Use Material 3 components and the existing green/neutral theme.
- Prefer small, focused edits; add regression tests for bug fixes.

### Database & Migrations
- Use **forward-only** Drift migrations that preserve existing user data.
- Respect foreign-key constraints and deletion rules; wrap multi-step writes in database transactions.
- Regenerate Drift code (`build_runner build`) after any schema change and add migration tests.
- Never manually edit generated `.g.dart` files or rewrite existing migration history.

### Historical Snapshots & Catalog Rules
- Grocery list items must store and preserve snapshots of **product name**, **brand**, and **unit** alongside product references.
- Catalog edits or archiving must never mutate historical grocery list items.
- Archived products cannot be selected for new grocery list items, but remain readable in historical records.
- Barcodes are stored in `product_barcodes`. Scanning the same product again in an active list increments its existing quantity rather than creating a duplicate row.

### Grocery Lists, Shopping History & Duplication
- **Active lists:** Editable. **Completed & Archived lists:** Read-only.
- **Completing a list:** Allowed even when some items remain unchecked; preserves all items and their checked states without moving unchecked items elsewhere.
- **Item rules:** Checked = purchased/in cart; Unchecked = not purchased. Quantity cannot fall below `1`.
- **Shopping History:** Displays only `Completed` lists (excludes `Active` and `Archived`), grouping Purchased and Unpurchased items separately.
- **Duplicating a Completed list:** Creates a new independent `Active` list with fresh UUIDs, copies all items, resets all checkboxes to unchecked, preserves quantities, units, estimated prices, notes, category, budget, product references, and snapshots, and guards against double-tap duplicate creation.
- **Terminology:** Always use **Estimated Spending** (never *Actual Spending*).

### Explicitly Excluded & Deferred Features (Do Not Implement Without Approval)
- **Excluded from active scope:** Store/Branch Management and Product Prices (keep GroceryMate simple and focused strictly on Grocery Lists, Product Catalog, Shopping History, and Statistics).
- **Deferred features:** Actual purchase price/quantity recording, price comparison, receipt OCR, cloud sync, user authentication, shared lists, AI recommendations, separate shopping session mode, and advanced analytics.

### Prohibited Changes
- Do not change application identifiers.
- Do not replace `ChangeNotifier` with Riverpod or another state library.
- Do not introduce a backend/API or implement excluded/deferred features (such as Store/Branch Management or Product Prices) without explicit approval.
- Do not perform broad refactors for narrowly scoped bug fixes.

---

## 5. Required Implementation Workflow

### Before Coding
1. Run `git status`, `git branch --show-current`, and `git log -1 --oneline`.
2. Inspect relevant feature files, controllers, repositories, and tests.
3. Confirm existing behavior that must stay intact and check whether a Drift schema migration is required.
4. Formulate a focused implementation plan.

### After Coding
1. Format code: `& $Dart format lib test`
2. Regenerate Drift code if schema changed: `& $Dart run build_runner build`
3. Run static analysis (`analyze`).
4. Run focused tests, then the full test suite (`test`).
5. Run `git diff --check` and `git status`.
6. Once all verification checks pass, automatically stage only the files created or modified for the completed task (`git add <specific-paths>`), commit them with a clear descriptive message, and push to the current remote feature branch (`git push -u origin HEAD`). Never push directly to `main` or `master`.
7. Report changed files, commit hash, push status, exact test results, and any unresolved issues. Never claim manual device testing was run if only automated tests executed.

---

## 6. Git Workflow & Safety Rules

- **Remote Repository:** `[https://github.com/Haerin30/GroceryMate.git](https://github.com/Haerin30/GroceryMate.git)`
- **Current Branch:** `feat/barcode-and-list-integration`
- **Automated Commit & Push Workflow:** Whenever a coding task is completed and passes formatting (`dart format`), static analysis (`analyze`), full automated tests (`test`), and `git diff --check`, the agent MUST automatically stage the files created or modified for that task, commit them with a clear descriptive message, and push to the current remote feature branch (`git push -u origin HEAD`).
- **Staging Safety:** Stage only files relevant to the completed task (`git add <specific-paths>`) rather than `git add -A`, so unrelated work-in-progress edits in the working tree are never committed accidentally.
- **Branch & History Safety:** Never push directly to `main` or `master`, and NEVER run destructive Git commands (`git push --force`, `git reset --hard`, `git clean`, `git rebase`, or rewriting history) without explicit user approval.
- Always preserve unrelated uncommitted user changes and provide a clear summary + verification report.

---

## 7. Current Project Status & Primary Workflow

- **Current Phase:** Post-Milestone 6A validation (Milestones 1–6A implemented; 162/162 automated tests passing; manual Android device validation pending).
- **Immediate Validation Priorities:** Finish Grocery List, Shopping History, Purchased vs. Unpurchased groups, Duplicate Completed List, restart persistence, physical Android barcode scanning, product snapshot stability, and older DB upgrade path. Do not start major new features until manual validation is complete.
- **Core Product Flow:** `Create Grocery List` → `Add Products` → `Manage Quantities` → `Check Purchased Items` → `Finish Grocery List` → `Review Shopping History` → `Duplicate for Future Shopping`.

---

## 8. Automated PR Review Focus (GitHub Actions)

When reviewing Pull Requests against this repository, prioritize flagging:
1. **Money & Quantity Bugs:** Any `double`/floating-point math used for PHP centavos or improper thousandths conversions.
2. **Database & Snapshot Regressions:** Schema edits missing forward-only migrations/tests, uncommitted `.g.dart` mismatches, or mutations that break historical product snapshots.
3. **Domain Rule Violations:** Edits allowing mutation of Completed/Archived lists, letting list item quantity drop below `1`, allowing archived products into new lists, or using "Actual Spending" instead of "Estimated Spending".
4. **Scope Creep:** Accidental edits to app identifiers, `ChangeNotifier` architecture, or explicitly excluded/deferred features (such as Store/Branch Management or Product Prices).
