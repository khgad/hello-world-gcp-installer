# Hello world application

A small web application in three parts:

| Part | Technology | Job |
|---|---|---|
| Front end | HTML and JavaScript, served by Node.js | Shows the page and forwards `/api/message` to the back end |
| Back end | Python, FastAPI | Reads the message from the database |
| Database | Firestore (Native mode) | Holds the message in `messages/hello`, field `text` |

```text
Browser -> Front end -> Back end -> Firestore
```

The browser never calls the back end directly. On Cloud Run the back end is private, and the
front end calls it with a short-lived identity token for its own service account.

## Run it locally

You need Docker with Docker Compose. No Google Cloud account is needed: the database is the
Firestore emulator.

```bash
docker compose up --build
```

Open http://localhost:8080. The page shows **Hello world**.

The back end is also available at http://localhost:8081/api/message for local testing.

Change the message, then reload the page:

```bash
docker compose run --rm seed python /local/seed.py "Hello again"
```

Stop everything. The local database is not kept:

```bash
docker compose down
```

## Settings

| Service | Variable | Required | Meaning |
|---|---|---|---|
| Front end | `BACKEND_URL` | Yes | Address of the back end |
| Front end | `BACKEND_AUTH` | No | `google` (default) sends an identity token. `none` is for local use only. |
| Back end | `GOOGLE_CLOUD_PROJECT` | Local only | Project that holds the database. Detected automatically on Cloud Run. |
| Back end | `FIRESTORE_DATABASE` | No | Database name. Default: `(default)` |
| Back end | `FIRESTORE_EMULATOR_HOST` | Local only | Address of the emulator. Never set it on Cloud Run. |
| Both | `PORT` | No | Port to listen on. Default: `8080`. Cloud Run sets it. |

Firestore has no host, username or password to configure. Access is controlled by IAM.

## Errors

| Problem | Back end returns | Front end returns | Page shows |
|---|---|---|---|
| Message missing | `404` | `502` | Could not load the message |
| Database unavailable | `503` | `502` | Could not load the message |
| Back end unavailable | - | `502` | Could not load the message |

The cause is written to the service logs. The page never shows a hard-coded greeting.

## Tests

```bash
docker build --target test -t hello-frontend-test frontend && docker run --rm hello-frontend-test
```

```bash
docker build --target test -t hello-backend-test backend && docker run --rm hello-backend-test
```

Local runs do not check IAM, because Cloud Run enforces it. That check needs a real deployment.
