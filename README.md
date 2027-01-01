# Shisho Demo Corpus

The media, covers, sidecars, and prepared database served by the Shisho Public Demo at `https://demo.shishobooks.com`.

- `library/`: the Books as Shisho organizes them, plus generated covers and sidecars.
- `config/shisho.db`: the prepared database. `config/cache/` is gitignored.
- `CORPUS.md`: per-work source, license basis, credit, and modifications. Read it before adding anything.
- `build-corpus.sh`: reproduces the downloads and conversions.
- `se-constraints.txt`: the versions of Standard Ebooks' tools that `build-corpus.sh` builds their editions with.
- `reading-history/`: writes the `demo` account's sample reading history into the prepared database (`cd reading-history && go run .`).
- `docker-compose.yml`: the authoring instance, a pinned Shisho release without Demo Mode.

A push to `master` triggers a demo deploy in `shishobooks/shisho`, which builds the latest Shisho release with this repository's `library/` and `config/shisho.db` baked in. How deploys work, and the one-time operator setup, are in that repository's `demo/README.md`.

## Authoring

The database is authored with Shisho itself. Nothing scans at demo startup, so whatever you commit is exactly what visitors see.

1. Start the authoring instance from this directory: `docker compose up`. This runs the release pinned in `docker-compose.yml` without Demo Mode, with `library/` mounted at `/media` and `config/` at `/config`. Open `http://localhost:5173`. While the container runs, read and change the database only through the instance (the UI or its API), never with `sqlite3` or another client on the host. SQLite's locks and its shared-memory index don't cross Docker Desktop's file sharing, so a host client can't see the container's connection, checkpoints the write-ahead log on exit, and corrupts the database. Stop the container first; a copy of `config/shisho.db` is safe to inspect at any time.
2. First time only (this repository already ships a prepared database, so this only applies to a rebuild from scratch):
   - Complete setup with the throwaway admin credential recorded in `CORPUS.md`. The database is public, so never use a real password.
   - Create one library at `/media` with file organization enabled and let the scan finish.
   - Create user `demo` with the Viewer role and password `shishodemo`, without requiring a password reset. Sign in as `demo` once to confirm the login lands on the library rather than a forced password change.
3. Curate metadata, series, genres, tags, and descriptions in the UI. Every Book description must end with a one-line credit and license so attribution is visible without leaving the app. Comic issues and episodes are one Book each inside their Series. CBZ covers come from a page inside the archive and cannot be uploaded: to give a comic a proper portrait cover, put the cover image in as the first page (`build-corpus.sh` composes one for Pepper&Carrot) and pick it in the cover page selector.
4. To add or replace works, put the files under `library/` (one directory per Book) while the instance runs, wait for the library monitor to import them, and add the work to `CORPUS.md` and `build-corpus.sh`. The library monitor can rescan a replaced file with a forced refresh, which takes the Book's title, authors, and File name from that file's tags even when another File supplied them, so give a replacement the tags the Book already has and check the Book afterwards.
5. Avoid a full library scan, which `docker-compose.yml` disables on a schedule: it re-reads every file whose size or modification time differs from the database. After a fresh clone or checkout that is every file, so a release that reads a format differently can change curated Books. If one runs, check the affected Books in the UI and correct them there before committing. Reverting sidecars alone does not undo it, because the curated values live in `config/shisho.db`.
6. Stop the container so SQLite checkpoints its write-ahead log (`sqlite3 config/shisho.db 'PRAGMA wal_checkpoint(TRUNCATE)'` makes sure).
7. Regenerate the `demo` user's sample reading history with `cd reading-history && go run .`. It replaces whatever reading that user has with the history in its `plan.go`, so rerun it after the library changes, and change the plan rather than reading in the authoring instance. The dates it writes don't need to be current: Demo Mode moves every date in the database at startup and each day after, so that the latest reading falls on yesterday.
8. Commit and push. `config/cache/` is gitignored; commit `config/shisho.db`, `library/`, covers, and sidecars. The push to `master` redeploys the demo.

Do not add supplements to the corpus. The generated download route serves supplements as originals, and only works that are freely redistributable belong in the demo.

### Moving to a new Shisho release

When a release changes the schema, bump the image in `docker-compose.yml` and repeat the loop, in one commit with the migrated database. The demo runs pending migrations at startup, but committing an already-migrated database keeps Machine cold starts short. A release's migrations can queue a full library scan on its first start, so check the curated Books before committing, as step 5 says.

A push to `master` deploys the latest release, which can't open a database migrated past it. Corpus work for an unreleased feature can be prepared on a branch (migrate a copy of the database with Shisho's own migrator and check it with a Demo Mode dev build, as Shisho's `docs/agents/docker-and-deploy.md` describes), but merge it only after the release carrying those migrations is out.
