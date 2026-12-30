# AGENTS.md

Guidance for coding agents. This is the only copy: `CLAUDE.md` imports it, and `.agents/skills/*` are symlinks to `.claude/skills/*`.

Household batch-cooking planner: a TypeScript API (`server/`) on top of a menu-checking core (`bc.ts`), and a Flutter Android client (`app/`). Domain vocabulary, identifiers, API routes, JSON fields and comments are in French — keep it that way. Text shown to users exists in French (the source language) and English: the API answers errors in the language of `Accept-Language` (French by default; write them with `t(fr, en)`, `bc/messages.ts`), the app opens in French whatever the phone language and keeps the « Langue » chosen on this phone, in Foyer or on the welcome screens (`app/lib/l10n/app_fr.arb` and `app_en.arb`, read through `context.t`). Recipes and the MCP writing instructions stay in French.

## Commands

Node 24 runs `.ts` files directly (type stripping) — there is no build step. `tsconfig.json` enforces `erasableSyntaxOnly`: no enums, namespaces or parameter properties, and relative imports keep their `.ts` extension.

```sh
npm test                                  # node --test, three files at a time (every *.test.ts, next to its module)
node --test server/foyers.test.ts         # one file
node --test --test-name-pattern="invite" server/foyers.test.ts   # one test
npm run typecheck                         # tsc --noEmit
npm run verifier                          # the whole Node gate, identical to CI and the pre-push hook
sh scripts/flutter-gate.sh                # the Flutter gate (analyze + tests), in the warm container if one is mounted on this worktree

node bc.ts check [YYYY-Www]               # validate menus/<week>.json, print report, write `estime` back
node bc.ts catalogue [terme]              # list catalog entries with CIQUAL mapping
node bc.ts ciqual <terme>                 # search the CIQUAL table
```

API tests run on in-memory PGlite, loaded from an already migrated copy (`baseMigree`, `baseVide` in `server/bases-tests.ts`; never `new PGlite()` in a test: 1 GB per file); `server/postgres.test.ts` only runs when `TEST_DATABASE_URL` is set (CI provides a Postgres 17 service).

Server entry: `DATABASE_URL=... node server/main.ts`. The server makes no LLM call and reads no API key: recipes come from the shared catalogue, the household's editor, or the user's own assistant through the MCP (`POST /mcp`, OAuth with a one-time code from the app; the phone token works too). An unknown ingredient is always rejected.

### Flutter (`app/`)

Native Flutter/Dart may be unavailable on a managed machine — run it in Docker (`ghcr.io/cirruslabs/flutter`, repo mounted at `/work`, workdir `/work/app`), `--platform linux/amd64` for `flutter build apk`. The app needs Flutter ≥ 3.47 (`material_ui`); the cirruslabs `stable` tag may lag, in which case build an image that runs `git checkout <version>` in its SDK.

For any UI work, use the `designing-mobile-ui` project skill. CI (`.github/workflows/app.yml`) runs `scripts/flutter-gate.sh` and the web build on PRs that touch `app/`, the workflow itself or the Flutter scripts, and also builds the debug bundle when the diff touches `app/android/`, `app/pubspec.yaml|lock`, the workflow itself, `scripts/flutter-gate.sh`, `scripts/flutter.Dockerfile` or `scripts/gradle-ci.properties`; merging to `main` builds no APK. A release builds, signs and publishes it, plus the web build the API serves at `/web/` (`releases/web`): `gh workflow run App --ref main`. Every release also keeps the signed Play Store bundle as a run artifact (`cocotte-play-<build>`); with `-f play_seul=true` it builds only that bundle and leaves the site untouched.

- `flutter test test/shots_test.dart --update-goldens` regenerates working screenshots in `test/shots/` from JSON fixtures in `test/shots_fixtures/` (not committed; diffs land in `test/failures/`).
- The API base URL defaults to prod; override with `--dart-define=API=http://...`.

### End-to-end checks on the emulator: the `verifier-app` skill

Every end-to-end check goes through the `verifier-app` project skill (`scripts/verif/`: doctor, launch, drive, evidence, cleanup). It runs a throwaway API and Postgres, a throwaway AVD restored from its clean snapshot and a debug APK, and replays the Maestro flows of `app/maestro/` for free (ideas are added through the MCP with fixed recipes, `scripts/verif/recettes-factices.ts`). Never drive the emulator by hand with `adb input`, uiautomator dumps and screenshots read one by one, never against production data or the emulator logged into the real household, never on port 3100 (watch-orca). Any UI change ships with its flow updated.

### Proving a change

The pre-push hook is the full suite: run the tests of what changed, then push, without `npm run verifier` first. Risky here, so checked by a verifier before the merge: `server/migrations/`; sign-in and household access (the token guard in `server/app.ts` and `server/http.ts`, `server/foyers.ts`, `server/comptes.ts`, `server/oauth*.ts`, `server/mcp.ts`, `membres.compte` in `server/sejours.ts`); privacy (`server/pages/`, erasing a household or a trip); allergy checks (`bc/regimes.ts`, `bc/allergenes*`).

### Gates

lefthook (installed by `npm install`) runs oxlint, tsc, the fallow ratchet and `scripts/gardes.ts` on commit, the commit-message style on commit-msg, and the full CI gate on push. `main` has no branch protection (the repo is public, so GitHub offers it, but it is not enabled): the pre-push hook is the lock — never `--no-verify`. GitHub auto-merge is off too: once a PR's CI is green, merge it with `gh pr merge --merge`; never push to `main` directly. A recurring mistake becomes an entry in `scripts/gardes.ts` (regex ban or pinned line, with what to do and why). No file may exceed 400 lines (oxlint `max-lines`, `scripts/gardes.ts` for Dart): split before adding. Complexity debt is the committed `.fallow/health-baseline.json`; regenerate it only in a behavior-preserving move, where its diff shows the same functions at new paths.

## Architecture

**`bc/` — pure domain core**, one module per concern (`types`, `catalogue`, `check`, `session`, `planning`, `nutrition`, `courses`, `regimes`…), each with its test next to it; `bc.ts` is only the CLI. Types (`Catalog`/`Item`, `Menu`, `Plat`, `Prep`, `Step`, `Foyer`) and the `check(menu, data)` function that computes shopping list, cost, nutrition (via CIQUAL codes), fridge/freezer planning and session duration, returning errors/warnings. The CLI works over the legacy file workflow (`menus/*.json` + `data/foyer.json`). The server reuses `check`, `menuErrors`, `dishCost`, `dishNutrition`, `lookup`, `toUnit` — domain rules belong in `bc/`, not in `server/`. An allergy is always read with `ecartsRecette` (`bc/regimes.ts`), which also searches every text of the recipe (`bc/allergenes-texte.ts`, words in `bc/allergenes-mots.ts` and `bc/allergenes-familles.ts`; a negation counts as the allergen except in the closed forms of `bc/allergenes-negation.ts`, where every word of the text must be a food or in `bc/allergenes-cuisine.ts`, and never in a recipe whose texts hint at a second version for someone: any `pour …` outside a closed list, `bc/allergenes-version.ts`); `ecarts` alone only sees the ingredients.

**Reference data (`data/`).** `ingredients.json` is the verified catalog (price, unit, shelf, CIQUAL code, aliases, icon), `reference.json` the allowed categories/shelves, `ciqual.json` a nutrition table generated by `scripts/ciqual.ts`. At startup the server merges DB-learned ingredients and aliases (`ingredients`, `ingredient_alias` tables) into the in-memory catalog.

**`server/` — Hono API.**
- `app.ts`: `createApp({ db, data, icons?, releases? })` registers one route file per feature, in order; dependencies are injected so tests (`server/fixtures.ts`, PGlite) pass no network. Bodies are validated with zod at the boundary (`parse()`), errors are thrown as `HttpError` and serialized as `{ erreurs: string[] }`. Auth: `POST /foyers` / `POST /foyers/rejoindre` return a device `jeton` (stored sha256-hashed); everything registered after the `/moi` guard needs `Authorization: Bearer <jeton>`.
- Weekly flow: `GET /semaines/:semaine` creates the week on first read → ideas arrive as unchosen propositions, from the catalogue (`POST .../proposer|completer`, `GET .../remplacer/:id`) or from the user's assistant (MCP `brief_semaine` → `verifier_recettes` → `ajouter_recettes`, first batch preselected within budget) → `PUT .../recettes/:id { portions, jour? }` chooses a recipe (0 unchooses; `jour`, a weekday 1 Monday … 7 Sunday turned into a plan day when planning, cooks it that evening instead of at the session, `null` puts it back) and returns the week with a live `apercu` (cost, duration, items, blocking errors; `check` only, no LLM) → `POST .../plan` (409 while a blocking error remains, for the app and the MCP alike) deterministically serves the chosen portions from Monday lunch onwards (one per member per meal, least-keeping dishes first; a recipe with a `jour` from that dinner on, never before, keeping from that day), stores the `Menu` as jsonb with the session = each recipe's steps end to end (`session_statut` set to `prete` at once) → `PATCH .../session/:n` ticks a cooking step and records who (`par`, `le`); timers (`POST .../minuteurs`) may carry `plat` + `etape`, and stopping one that rang ticks that step. The weekly portion target and budget are household settings (`portions_semaine`, `budget_max`).
- Trips (`sejours.ts`, `presences.ts`, rules in `bc/sejours.ts`): a trip is a `foyers` row with a first and a last meal; without dates it is a home. `membres.suit` points a trip's record at the home record it follows: `modifier` copies the profile (allergies included) to unfinished trips in the same write, and it never grants access; only `membres.compte` opens another household, and claiming a record by code clears it. At each meal a person eats in one place (`present`), so `contexte` leaves the absent out of a home's week; a validated week never moves by itself, `weekResponse` says what changed (`changements`) and what to finish before leaving (`avant_depart`). Dates are local civil dates, never converted.
- `db.ts`: minimal `Db` interface (`query`, `exec`) over postgres.js; `migrate()` applies `server/migrations/NNN_*.sql` in order, each file in one implicit transaction. Add a new numbered file; never edit an applied one.
- `envies.ts`: the envies vocabulary (`data/envies.json`), the stored scores (`envies` table: 1 for the envies an assistant tagged a recipe with through `ajouter_recettes`, 0 for the others) and their per-household ranks; `consignes.ts` and `redaction.ts`: the writing instructions and household brief given to the assistant, and the checks run on its recipes. Icons, illustrations (gouache, shown by older apps) and photos are only served (`statiques.ts`), never generated by the server; `photos.ts` holds the import of generated photos (`scripts/photos.ts`, undone by batch name) and when a copied or edited recipe keeps its photo: same ingredient names.

**`app/lib/` — Flutter client, one folder per feature** (`semaine`, `courses`, `cuisine`, `recettes`, `foyer`, `onboarding`) plus `core/`: `api.dart` is a thin HTTP wrapper (throws `ApiError` with the server's `erreurs`), `state.dart` holds a single `AppState` `ChangeNotifier` exposed through `AppScope`, `ui.dart`/`weeks.dart` the shared helpers (`snack`, `euros`, `decimal`…), `home.dart` the tab shell. Tests mirror features in `app/test/`, shared fakes in `app/test/fixtures/`. The token lives in `flutter_secure_storage`. The app checks `/app/version` against its `BUILD` dart-define to offer APK updates.

## Deployment

Push to `main` → `.github/workflows/deploy.yml` runs `npm run verifier`, pushes the image to GHCR, then the self-hosted runner on homeServer1 pulls it and recreates the `batch-cooking` container behind Traefik at https://batch.tripot.dev (shared Postgres, `.env` in `/opt/batch-cooking`). The deploy job runs `scripts/deploy/deploy.sh`: when the new image does not start or `/pret` (which queries the database) does not answer, the previous image comes back and the run fails; `sh scripts/deploy/rollback-smoke.sh` proves it on a throwaway Docker stack — run it after touching the deploy. `/sante` (the image's HEALTHCHECK, which Traefik follows) only says the process answers: keep the database out of it, or an outage turns the whole site into a 404; monitoring watches `/pret`. Migrations are never undone, so the previous image must run on the new schema: only add (tables, nullable or defaulted columns); drop or rename in a later deploy. PRs run the same gate plus an image build (`test.yml`). The Android emulator and any client pointing at the default API use **production data**.
