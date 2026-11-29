---
name: verifier-app
description: Prove a change to the batch-cooking app works end to end on a throwaway Android emulator — local throwaway API and Postgres, throwaway AVD restored from its clean snapshot, debug APK, Maestro journeys, evidence folder. Use before calling any app/ or server/ change done, or to reproduce a user journey.
---

# verifier-app

Every step is a script in `scripts/verif/`, run from the worktree root. Do the steps in order: **Doctor → Launch → Drive → Evidence → Cleanup**. State lives in `.verif/` (gitignored). The scripts never touch production data or the emulator logged into the real household. Don't work around them with `adb input`, a hand-started API or another AVD.

The server makes no LLM call, so every run is free. The local API (`scripts/verif/api.ts`) runs the real server with a seeded shared catalogue; the week's ideas are added through the MCP (`ajouter_recettes`) with the fixtures of `scripts/verif/recettes-factices.ts`, and the real checks still run.

## Doctor

```sh
sh scripts/verif/doctor.sh
```

Checks docker, disk space, images, node, java, maestro, adb/emulator/avdmanager, system image and ports. `KO` blocks and is followed by the exact command that fixes it (exit code 1 while one remains); `!!` is a non-blocking warning. Pruning Docker or deleting files is the user's call: ask first.

## Launch

```sh
sh scripts/verif/launch.sh
```

Brings up Postgres in memory, the API (port ≥ 3150, never 3100), the throwaway AVD `verif-bc-<worktree>` and the debug APK built against that API, then installs it. It ends with `prêt : SERIAL=… PORT=…`.

- **Langue.** The debug APK is built with `--dart-define=LOCALE=fr` (`LANGUE_APP` in `commun.sh`), so it ignores the phone language (the Play image has no root to change it) and the flows assert French; a language change rebuilds the APK (`.verif/apk.langue`). To see English on the device: `VERIF_LANGUE=en sh scripts/verif/launch.sh`, a throwaway flow with English texts, then launch again without it. Never commit a flow that needs English.
- **Snapshot `propre`.** The first boot is cold and wiped (`-wipe-data`); once the APK is installed and its data cleared, Launch saves the AVD snapshot `propre`. Every later boot restores it (`-snapshot propre -no-snapshot-save`, ≈ 2 s) with the APK already in it. After each (re)install the snapshot is saved again, so it always holds the current APK with empty app data. Launch falls back to a cold boot by itself when the restore fails or when the system image or the emulator changed (fingerprint in `~/.android/avd/<AVD>.avd/verif-instantane`).
- **Timings** (measured): warm after Cleanup with unchanged `app/` ≈ 5 s; `app/` edited ≈ 35 s (incremental build in the kept Flutter container, then install and snapshot); cold (new worktree or after `cleanup.sh --tout`) ≈ 2 min 10, the APK build running while the emulator boots.
- Idempotent: rerun it after editing `app/` and it only rebuilds and reinstalls the APK. The APK is reused across Cleanup as long as `app/` sources and the API port are unchanged (`.verif/apk.port`).

## Drive

```sh
sh scripts/verif/drive.sh                     # full journey from the clean snapshot (≈ 6 min 15 free)
sh scripts/verif/drive.sh --semaine-prete     # household + validated week seeded through the API, then rejoindre depense courses cuisine supprimer-foyer (≈ 4 min)
sh scripts/verif/drive.sh --depuis-diff       # flows picked from git diff origin/main, full journey when in doubt
sh scripts/verif/drive.sh --shards 2          # full journey split over two emulators, ≈ 4 min (takes BOTH emulator slots)
sh scripts/verif/drive.sh courses cuisine     # chosen flows of app/maestro/, in order, without .yaml, on the current screen
```

- A run from the start (no flow named, `--semaine-prete`, `--depuis-diff`) first restores the snapshot `propre`: app installed, empty data, whatever the previous run left. No `reset.sh` needed between runs; the throwaway database just keeps the older households.
- `--depuis-diff` reads `git diff origin/main --name-only` plus untracked files: only `app/lib/courses/`, `app/lib/cuisine/` and their flows → `--semaine-prete` then `rejoindre` + `depense` + `courses` and/or `cuisine` (≈ 2 min 30 for courses); `*.md`, `.claude/`, `.github/`, `app/test/` are ignored; anything else (semaine, onboarding, foyer, core, server, bc, scripts…) → full journey.
- `--shards 2` launches a second emulator (`VERIF_INSTANCE=2`, AVD `verif-bc-<worktree>-2` with its own snapshot, same database, API and APK) and plays one chain per emulator in parallel, a seeded household per chain. Flows are chained, so they can't be spread file by file (that is what `maestro test --shard-split` does, unordered); the split is fixed: full journey → emulator 1 `creer-foyer ma-semaine contraintes`, emulator 2 `rejoindre depense courses cuisine supprimer-foyer` (all 8 flows); with `--semaine-prete` → `rejoindre depense courses` | `rejoindre cuisine supprimer-foyer` (≈ 2 min 50 instead of 3 min 40). Shard-2 evidence is suffixed `@2`. Take both emulator slots first; free API only.

- Flows chain: each one starts on the screen where the previous one ends (`creer-foyer → ma-semaine → contraintes → courses → cuisine → supprimer-foyer`, which erases the household and must stay last; `rejoindre` ends where `contraintes` does, `depense` follows `rejoindre` only and ends where it started). Run a later flow alone only after its predecessors, or after `--semaine-prete`.
- Drive stops at the first failing flow, exits 1, and prints `flow OK|KO durée`.
- After a UI change, update or add the flow in `app/maestro/` in the same change. `tapOn` / `scrollUntilVisible` target `{ id: "…" }`, set in `app/lib` with `Semantics(identifier: '…')` around the whole tappable widget (kebab-case French, variable part through `repere()`); text only checks content (`assertVisible`, `"(?s).*fragment.*"`), because Flutter merges title, subtitle and « Onglet N sur 4 » into one node. `scripts/gardes.ts` enforces it and `app/test/maestro_test.dart` fails when a flow's id no longer exists in `app/lib`.
- To explore a new screen or debug a failing step, use the `android-emulator` skill (agent-device) with `--serial <SERIAL from .verif/etat.env>`, then turn what you learned into a flow. Take screenshots only where a visual must be judged.

## Evidence

```sh
sh scripts/verif/evidence.sh
```

`resume.txt` says « modifs non commitées » when the worktree has uncommitted changes: the run proved the working tree, not HEAD. Evidence fills the last run's folder `.verif/preuves/<timestamp>/` and prints its `resume.txt`: flows OK/KO, the first failure message and its screenshots, the count of API errors and Android crashes. The folder holds `<flow>.xml` (JUnit), `<flow>.log`, `<flow>/` (Maestro screenshots, commands, hierarchy), `api.log` (this run only), `logcat.txt`, `etat.txt` (database state). When reporting, quote `resume.txt` and look at a failure screenshot before guessing.

## Cleanup

```sh
sh scripts/verif/cleanup.sh          # stop everything, keep what makes the next run warm
sh scripts/verif/cleanup.sh --tout   # also delete the AVDs (with their snapshot) and the Flutter container: when the worktree is done
```

Stops the API and the emulators (the second one of `--shards 2` too), deletes the Postgres container, then `etat.env`. By default the AVD `verif-bc-<worktree>` (and `-2`) with its snapshot and the Flutter container `flutter-apk-<worktree>` stay, so the next Launch takes seconds. Evidence folders stay. Run it when the verification is over, including after a failure. Doctor warns when more than 4 `verif-bc-*` AVDs pile up (3 to 6 GB each).

## Helpers

| Need | Command |
|---|---|
| Empty household without relaunching (database truncated, app data cleared) | `sh scripts/verif/reset.sh` |
| Household Camille + Sam + Lina (peanut allergy) with this week validated, shopping day = yesterday (its spend prompt is due), free; prints `CODE=…` | `node scripts/verif/semaine-prete.ts` |
| Read what the API stored (households, members, weeks, statuses, ticked steps) | `node scripts/verif/etat.ts` |
| Put the emulator back in the clean snapshot by hand (app installed, empty data) | `adb -s <SERIAL> emu avd snapshot load propre` |
| Second emulator on the same API (what `--shards 2` launches) | `VERIF_INSTANCE=2 sh scripts/verif/launch.sh` |

## Known pitfalls

- After `cuisine.yaml` the week has ticked steps: revalidating asks for a confirmation that no flow expects. Rerun from the start (`drive.sh` or `--semaine-prete`, which restore the snapshot), not a lone later flow.
- `ma-semaine` and `contraintes` wait up to 7 min for ideas: on the free path that is instant, so a long wait means the API is down (`tail .verif/api.log`).
- APK build: `.verif/apk.log`. Dart can't reach pub.dev over IPv6 from colima, so dependencies come from the shared pub cache (`flutter pub get --offline`). A new dependency needs one online `pub get` in the container.
- `scripts/verif/recettes-factices.test.ts` proves the fake recipes still pass the server's checks; if it fails after a server change, fix the fixture, not the checks.
