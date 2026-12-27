@AGENTS.md

## Claude Code

- Run long `make` builds and tests (`make test`, `make build-android`, `make apk`) in the background, and wait to be
  notified instead of polling. A clean build can take over 20 minutes.
- To try the app-porting skill on an app, link it into that app's `.claude/skills/` (see
  [docs/porting-an-app.md](docs/porting-an-app.md)).
- `.claude/settings.json` allows the read-only and check commands this repository uses without a prompt. Put
  machine-specific settings in `.claude/settings.local.json`, which git ignores.
