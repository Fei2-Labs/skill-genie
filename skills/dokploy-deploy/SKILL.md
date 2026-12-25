---
name: "dokploy-deploy"
description: "Deploy or rebuild applications on a Dokploy instance through its API with an x-api-key header. Handles the API key, finding the target service, triggering deploy/rebuild, and verifying the deployment. The web panel is private-network only; agents never type panel passwords."
license: "MIT"
metadata: {"version":"2.0.0","category":"deployment","license":"MIT","tags":["dokploy","deployment","api","docker"],"hermes":{"tags":["dokploy","deployment","api","docker"]}}
---

# Dokploy Deploy

Deploy or rebuild an application on a Dokploy instance through the Dokploy API, without the web UI.

## When to use

- User asks to deploy, redeploy, or rebuild an app on Dokploy
- Code has been pushed but Dokploy didn't auto-deploy (webhook misconfigured, CI secret missing, etc.)
- Need to verify a deployment completed and the live site reflects the latest code

## How the panel is exposed (read first)

Many hardened Dokploy hosts lock the public panel hostname (e.g. `dokploy.example.com`) with a reverse-proxy rule. On such a host the public hostname only lets through:

- `/api/deploy/*` (GitHub and CI deploy webhooks), and
- `/api/*` requests that carry an `x-api-key` header.

Everything else on the public hostname, including `/login` and the dashboard, returns **403**. That 403 is intentional, not an outage. **Do not remove or edit the lock to get in.** Use the API key path below. The web panel itself opens only over the private network (e.g. Tailscale): `http://<host-private-name>:3000`. The host's own docs record its exact address, lock file and rollback.

## Prerequisites

1. **Dokploy URL** — the public panel hostname for API calls (e.g. `https://dokploy.example.com`).
2. **API key** — a Dokploy API key, stored in `rbw` (e.g. a custom field on the `<project>-dokploy` entry; read it with `rbw get --full`). If none exists, ask the owner to create one in the panel (Profile → API/CLI) over the private network and save it to `rbw`. Do not log in to create it yourself.
3. **Application ID** — the Dokploy service ID (e.g. `7FAexyVPdsg9uJaw9ezBF`). See step 2.

## Security rules (NEVER skip)

- **Agents never type the panel username or password.** Signing in to the web panel is the owner's job. If a task truly needs the UI, hand the private-network address to the owner.
- **Never display the API key.** Write it straight into a mode-600 header file and pass that file to curl. Delete the file when done:
  ```bash
  H="$(mktemp)"; chmod 600 "$H"
  rbw get --full <rbw-key> | sed -n 's/^API key: /x-api-key: /p' > "$H"   # adjust the field name to the entry
  test -s "$H" && echo "header file ok" || echo "API key field not found"
  ```
  Never echo the key, put it inline in a command, or put it on stdin ahead of a `bash -s` script.
- Never write the key to a tracked file or a log.

## Deploy flow

All calls go to `https://<dokploy-url>/api/<router>.<procedure>` with `-H @"$H"`.

### Step 1: Check the key works

```bash
curl -s -o /dev/null -w '%{http_code}\n' -H @"$H" https://<dokploy-url>/api/project.all
```

`200` = key valid. `401` = key wrong or revoked (ask the owner for a new one). `403` with no body = the header did not reach the proxy (check the header file).

### Step 2: Find the application ID (if not known)

```bash
curl -s -H @"$H" https://<dokploy-url>/api/project.all \
  | jq -r '.[] | .name as $p | .environments[]? | (.applications[]? | "\($p)\tapp\t\(.name)\t\(.applicationId)"), (.compose[]? | "\($p)\tcompose\t\(.name)\t\(.composeId)")'
```

Older Dokploy versions put `applications` and `compose` directly on the project; drop the `.environments[]?` step if the output is empty.

### Step 3: Trigger deploy

```bash
curl -s -w '\n%{http_code}\n' -X POST -H @"$H" -H 'Content-Type: application/json' \
  -d '{"applicationId":"<APP_ID>"}' https://<dokploy-url>/api/application.deploy
```

- Rebuild instead of deploy: `application.redeploy`.
- Compose service: `compose.deploy` with `{"composeId":"<COMPOSE_ID>"}`.

A `200` means the deploy was queued.

### Step 4: Wait for build and verify

```bash
curl -s -H @"$H" "https://<dokploy-url>/api/deployment.all?applicationId=<APP_ID>" \
  | jq -r '.[0] | "\(.status)\t\(.createdAt)\t\(.title)"'
```

Wait for `done` (or `error`), then check the live site:

```bash
curl -s https://<target-url>/ | grep -o '<expected-pattern>' | sort | uniq -c
```

Example: verify a URL changed from `admin.example.com` to `club.example.com`:
```bash
curl -s https://example.com/ | grep -o 'admin.example\|club.example' | sort | uniq -c
```

Finally: `rm -f "$H"`.

## Alternative: checking service configuration

```bash
curl -s -H @"$H" "https://<dokploy-url>/api/application.one?applicationId=<APP_ID>" \
  | jq '{buildType, buildPath, dockerfile, dockerContextPath, branch, autoDeploy, sourceType}'
```

Key fields to verify:
- `buildPath` — should be `/` (repo root)
- `dockerfile` — path to Dockerfile (e.g. `apps/landing/Dockerfile`)
- `dockerContextPath` — should be `.` (repo root)
- `autoDeploy` — `true` for deploy on push
- `branch` — `main`

Do not print the `env` field: it holds secrets.

## Troubleshooting

- **403 on the public hostname**: expected for anything except `/api/deploy/*` and `/api/*` with `x-api-key`. Use the API key. Never remove the proxy lock.
- **404 on an API call**: the procedure name may differ between Dokploy versions. Read `https://<dokploy-url>/api/settings.getOpenApiDocument` with the key, or the Dokploy API docs for your version.
- **Deploy triggered but site unchanged**: check the deployment status in step 4 (`error` = build failed), then the env vars (especially `NUXT_PUBLIC_*` vars that control URLs). For build logs, ask the owner to open the panel over the private network.
- **Auto-deploy not working**: Dokploy's "On Push" trigger needs the GitHub App webhook or a `/api/deploy/<token>` webhook. If only CI `DOKPLOY_*_WEBHOOK_URL` secrets exist, those are a separate path. Check which mechanism the other working services use.
