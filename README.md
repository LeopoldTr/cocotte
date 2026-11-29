# Cocotte

A household batch-cooking planner. The family states its constraints (members, diets, allergies, budget, equipment, cooking day), picks a week of recipes, and the app turns them into a shopping list, a fridge/freezer plan and a guided cooking session for one or two cooks.

The server makes **no LLM call**. Recipes come from a shared catalogue, from the household's own editor, or from the user's own assistant (Claude, ChatGPT…) connected through an MCP server with OAuth. The app is in French and English.

- `bc/`: the domain core (menu checks, shopping list, cost, nutrition through CIQUAL, fridge/freezer planning, session).
- `server/`: a Hono API on Node 24 and Postgres, plus the MCP endpoint (`POST /mcp`) and its OAuth 2.1 authorization server.
- `app/`: the Flutter Android client.

The code, identifiers and comments are in French.

## Self-hosting

You need Node 24, Postgres 15 or later, and a domain served over HTTPS (assistants only connect to an `https` MCP server).

```sh
docker build -t cocotte .
docker run -d -p 3000:3000 -e DATABASE_URL=postgres://user:pass@host:5432/cocotte cocotte
```

Or without Docker:

```sh
npm ci --omit=dev
DATABASE_URL=postgres://… node server/main.ts
```

Migrations run at startup. Optional variables: `PORT` (3000), `ICONS_DIR`, `RELEASES_DIR` (where `/app/version` and the APK are served from).

Behind a reverse proxy, forward `X-Forwarded-Proto` and `X-Forwarded-Host`: the OAuth metadata announces the public `https` URLs from them.

A new instance starts with an empty shared catalogue. Households still get recipes from their own editor or from their assistant.

### The app

Build the APK against your server:

```sh
cd app
flutter build apk --dart-define=API=https://your-domain
```

The app needs Flutter 3.47 or later.

### Connecting an assistant

In the app, open **Foyer → Connecter ton assistant** and add `https://your-domain/mcp` as a custom connector in Claude or ChatGPT. When the assistant opens the authorization page, enter the one-time code the app shows. The assistant can then read the household brief, check its recipes against the catalogue, and add them to a week.

## Development

```sh
npm install          # also installs the git hooks (lefthook)
npm run verifier     # lint, typecheck, guards, complexity ratchet, tests (in-memory PGlite)
sh scripts/flutter-gate.sh   # Flutter analyze + tests
```

See `CLAUDE.md` for the architecture and conventions.

## License

The code is under the [GNU AGPL v3](LICENSE). If you run a modified version as a network service, you must offer its source to its users.

Reference data and fonts keep their own licenses: see [DONNEES.md](DONNEES.md).
